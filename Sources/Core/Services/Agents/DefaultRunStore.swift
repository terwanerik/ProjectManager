import Foundation
import OSLog

/// Run records as one JSON file, written atomically.
public actor DefaultRunStore: RunStore {
    private let url: URL
    private let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "App",
        category: "DefaultRunStore"
    )

    public init(url: URL) {
        self.url = url
    }

    public func load() async throws(RunStoreError) -> [AgentRun] {
        guard FileManager.default.fileExists(atPath: url.path) else {
            return []
        }
        do {
            let data = try Data(contentsOf: url)
            return try JSONDecoder().decode([AgentRun].self, from: data)
        } catch {
            logger.error("Load failed: \(error.localizedDescription)")
            throw .unreadable(
                backup: UnreadableFile.moveAside(url, now: Date())
            )
        }
    }

    public func save(_ runs: [AgentRun]) async throws(RunStoreError) {
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try encoder.encode(runs).write(to: url, options: .atomic)
        } catch {
            throw .writeFailed(error.localizedDescription)
        }
    }
}
