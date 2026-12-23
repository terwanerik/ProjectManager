import Foundation
import OSLog

/// Reads the Claude usage on a timer into the `Workspace` and ends a usage
/// override once its window reset.
@MainActor
public final class UsagePoller {
    private let workspace: Workspace
    private let service: any UsageService
    private let settingsStore: any SettingsStore
    private let interval: Duration
    private let now: @Sendable () -> Date
    private let sleep: @Sendable (Duration) async throws -> Void
    private var task: Task<Void, Never>?
    private var isPolling = false
    private let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "App",
        category: "UsagePoller"
    )

    public init(
        workspace: Workspace,
        service: any UsageService,
        settingsStore: any SettingsStore,
        interval: Duration = .seconds(120),
        now: @escaping @Sendable () -> Date = { .now },
        sleep: @escaping @Sendable (Duration) async throws -> Void = {
            try await Task.sleep(for: $0)
        }
    ) {
        self.workspace = workspace
        self.service = service
        self.settingsStore = settingsStore
        self.interval = interval
        self.now = now
        self.sleep = sleep
    }

    /// Starts the polling loop. Does nothing when it already runs.
    public func start() {
        guard task == nil else { return }
        task = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                await self.poll()
                let interval = self.interval
                let sleep = self.sleep
                do {
                    try await sleep(interval)
                } catch {
                    return
                }
            }
        }
    }

    public func stop() {
        task?.cancel()
        task = nil
    }

    /// Polls once in the background, e.g. when an agent run finished.
    public func pollNow() {
        guard !isPolling else { return }
        Task { await poll() }
    }

    /// Reads the usage once. `unavailable` clears it (never blocks); other
    /// errors keep the last value.
    public func poll() async {
        guard !isPolling else { return }
        isPolling = true
        defer { isPolling = false }
        do {
            let usage = try await service.fetch()
            workspace.usage = usage
            await expireOverrideIfNeeded(usage)
        } catch {
            switch error {
            case .unavailable:
                logger.info("Usage unavailable for this login")
                workspace.usage = nil
            default:
                logger.error(
                    "Usage failed: \(error.localizedDescription)"
                )
            }
        }
    }

    private func expireOverrideIfNeeded(_ usage: ClaudeUsage) async {
        let settings = workspace.settings
        guard let until = settings.usageOverrideUntil else { return }
        let passed = until != .distantFuture && until <= now()
        let dropped = usage.highestPercent
            < (settings.usageOverrideStartPercent ?? Int.max)
        guard passed || dropped else { return }
        workspace.endUsageOverride()
        logger.info(
            "Usage override ended: \(passed ? "reset" : "percent dropped")"
        )
        do {
            try await settingsStore.save(workspace.settings)
        } catch {
            logger.error(
                "Settings save failed: \(error.localizedDescription)"
            )
        }
    }
}
