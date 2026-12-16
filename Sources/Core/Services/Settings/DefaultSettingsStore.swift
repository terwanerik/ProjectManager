import Foundation
import OSLog

public actor DefaultSettingsStore: SettingsStore {
    private let paths: AppPaths
    private let pollInterval: Duration
    private let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "App",
        category: "SettingsStore"
    )

    public init(paths: AppPaths, pollInterval: Duration = .seconds(2)) {
        self.paths = paths
        self.pollInterval = pollInterval
    }

    public func load() async throws(SettingsError) -> AppSettings {
        guard FileManager.default.fileExists(atPath: paths.settings.path)
        else { return .defaults }
        return try read(paths.settings)
    }

    public func save(_ settings: AppSettings) async throws(SettingsError) {
        do {
            try FileManager.default.createDirectory(
                at: paths.root,
                withIntermediateDirectories: true
            )
            try SettingsJSON.encode(settings)
                .write(to: paths.settings, options: .atomic)
        } catch {
            throw .writeFailed(error.localizedDescription)
        }
    }

    public func proposal() async -> AppSettings? {
        guard
            FileManager.default.fileExists(atPath: paths.proposedSettings.path)
        else { return nil }
        do {
            return try read(paths.proposedSettings)
        } catch {
            logger.error(
                "Proposal unreadable: \(error.localizedDescription)"
            )
            return nil
        }
    }

    public func proposals() async -> AsyncStream<AppSettings?> {
        AsyncStream { continuation in
            let task = Task { await self.poll(continuation) }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    public func applyProposal() async throws(SettingsError) {
        guard
            FileManager.default.fileExists(atPath: paths.proposedSettings.path)
        else { throw .noProposal }
        let proposed = try read(paths.proposedSettings)
        try await save(proposed)
        try await discardProposal()
    }

    public func discardProposal() async throws(SettingsError) {
        guard
            FileManager.default.fileExists(atPath: paths.proposedSettings.path)
        else { return }
        do {
            try FileManager.default.removeItem(at: paths.proposedSettings)
        } catch {
            throw .writeFailed(error.localizedDescription)
        }
    }

    private func read(_ url: URL) throws(SettingsError) -> AppSettings {
        do {
            return try SettingsJSON.decode(Data(contentsOf: url))
        } catch {
            throw .readFailed(error.localizedDescription)
        }
    }

    private func modificationDate() -> Date? {
        do {
            return try paths.proposedSettings
                .resourceValues(forKeys: [.contentModificationDateKey])
                .contentModificationDate
        } catch {
            return nil // The file does not exist.
        }
    }

    private func poll(
        _ continuation: AsyncStream<AppSettings?>.Continuation
    ) async {
        var last = modificationDate()
        continuation.yield(await proposal())
        while !Task.isCancelled {
            do {
                try await Task.sleep(for: pollInterval)
            } catch {
                break
            }
            let current = modificationDate()
            guard current != last else { continue }
            last = current
            continuation.yield(await proposal())
        }
        continuation.finish()
    }
}
