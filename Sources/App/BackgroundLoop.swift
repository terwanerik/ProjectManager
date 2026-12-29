import Foundation
import OSLog

/// One polling task per tracked repository: sync GitHub into the
/// `Workspace`, let the pipeline act, then notify.
@MainActor
public final class BackgroundLoop {
    private let workspace: Workspace
    private let sync: GitHubSync
    private let driver: PipelineDriver
    private let notifications: any NotificationService
    private let sleep: @Sendable (Duration) async throws -> Void
    private let onRunFinished: (@MainActor () -> Void)?
    private var tasks: [String: Task<Void, Never>] = [:]
    private var notified: Set<String> = []
    private var sleeping: Set<String> = []
    private var wakePending: Set<String> = []
    private let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "App",
        category: "BackgroundLoop"
    )

    public init(
        workspace: Workspace,
        sync: GitHubSync,
        driver: PipelineDriver,
        notifications: any NotificationService,
        sleep: @escaping @Sendable (Duration) async throws -> Void = {
            try await Task.sleep(for: $0)
        },
        onRunFinished: (@MainActor () -> Void)? = nil
    ) {
        self.workspace = workspace
        self.sync = sync
        self.driver = driver
        self.notifications = notifications
        self.sleep = sleep
        self.onRunFinished = onRunFinished
        driver.onRunFinished = { [weak self] id in
            self?.wake(repositoryID: id)
            self?.onRunFinished?()
        }
    }

    private static let placeholderRetry: TimeInterval = 5

    /// Starts loops for new repositories and stops those that were removed.
    /// Call it after the tracked repositories change.
    public func reconcile() {
        let tracked = Set(workspace.repositories.map(\.id))
        let toStop = tasks.keys.filter { !tracked.contains($0) }.sorted()
        let toStart = tracked.filter { tasks[$0] == nil }.sorted()
        if !toStop.isEmpty || !toStart.isEmpty {
            logger.info(
                """
                Reconcile: start \(toStart, privacy: .public) \
                stop \(toStop, privacy: .public)
                """
            )
        }
        for (id, task) in tasks where !tracked.contains(id) {
            task.cancel()
            tasks[id] = nil
            sleeping.remove(id)
            wakePending.remove(id)
        }
        for id in tracked where tasks[id] == nil {
            tasks[id] = Task { [weak self] in
                while !Task.isCancelled {
                    guard let self else { return }
                    let log = self.logger
                    let start = ContinuousClock.now
                    log.debug("Pass start \(id, privacy: .public)")
                    await self.iterate(repositoryID: id)
                    let ms = Int(
                        (ContinuousClock.now - start) / .milliseconds(1)
                    )
                    log.debug(
                        """
                        Pass end \(id, privacy: .public) in \
                        \(ms, privacy: .public)ms
                        """
                    )
                    if ms > 60_000 {
                        log.error(
                            """
                            Pass for \(id, privacy: .public) took \
                            \(ms, privacy: .public)ms
                            """
                        )
                    }
                    if self.wakePending.remove(id) != nil {
                        log.info(
                            """
                            Woken during pass; running \
                            \(id, privacy: .public) again
                            """
                        )
                        continue
                    }
                    let delay = self.delay(for: id)
                    self.sleeping.insert(id)
                    log.debug(
                        """
                        Sleeping \(id, privacy: .public) for \
                        \(Int(delay), privacy: .public)s
                        """
                    )
                    do {
                        try await self.sleep(.seconds(delay))
                    } catch {
                        log.debug("Loop for \(id, privacy: .public) ended")
                        return
                    }
                    self.sleeping.remove(id)
                }
            }
        }
    }

    public func stop() {
        logger.info("Stopping \(self.tasks.count, privacy: .public) loops")
        tasks.values.forEach { $0.cancel() }
        tasks = [:]
        sleeping = []
        wakePending = []
    }

    /// Runs the next pass now, so the next issue starts as soon as an
    /// agent run ends instead of after the poll interval.
    public func wake(repositoryID: String) {
        guard tasks[repositoryID] != nil else {
            logger.info(
                "Wake \(repositoryID, privacy: .public) ignored: no loop"
            )
            return
        }
        guard sleeping.remove(repositoryID) != nil else {
            logger.info(
                """
                Wake \(repositoryID, privacy: .public) pending: \
                pass running
                """
            )
            wakePending.insert(repositoryID)
            return
        }
        logger.info(
            "Wake \(repositoryID, privacy: .public): restarting loop"
        )
        tasks[repositoryID]?.cancel()
        tasks[repositoryID] = nil
        reconcile()
    }

    /// One pass for a repository; never throws.
    public func iterate(repositoryID: String) async {
        guard
            var repository = workspace.repositories.first(
                where: { $0.id == repositoryID }
            )
        else {
            logger.info(
                """
                Pass \(repositoryID, privacy: .public): \
                repository no longer tracked
                """
            )
            return
        }
        if repository.isPlaceholder {
            repository = await sync.resolvePlaceholder(repository)
            // GitHub may answer with another id (renamed or other case).
            guard repository.id == repositoryID else {
                logger.info(
                    """
                    Placeholder \(repositoryID, privacy: .public) resolved \
                    to \(repository.id, privacy: .public)
                    """
                )
                return reconcile()
            }
            guard isTracked(repository) else {
                logger.info(
                    """
                    Pass \(repositoryID, privacy: .public): \
                    repository no longer tracked
                    """
                )
                return
            }
        }
        await sync.refreshAccountIfNeeded()
        await sync.refresh(repository)
        guard isTracked(repository) else {
            logger.info(
                """
                Pass \(repositoryID, privacy: .public): \
                repository no longer tracked
                """
            )
            return
        }
        let isPaused = workspace.isPaused
            || workspace.settings(for: repository.id).isPaused
        logger.debug(
            """
            Pass \(repositoryID, privacy: .public) \
            paused=\(isPaused, privacy: .public)
            """
        )
        if repository.isPlaceholder {
            logger.info(
                """
                Skipping pipeline for \(repositoryID, privacy: .public): \
                repository not loaded yet
                """
            )
        } else {
            // Paused repositories still clean up after merged pull requests.
            await driver.tick(repository, cleanUpOnly: isPaused)
        }
        await notifyNewlyBlocked()
        await notifications.setBadge(workspace.needsYouCount)
    }

    private func isTracked(_ repository: Repository) -> Bool {
        workspace.repositories.contains { $0.id == repository.id }
    }

    /// Notifies once per newly blocked issue; an issue that is no longer
    /// blocked is forgotten, so blocking it again notifies again.
    private func notifyNewlyBlocked() async {
        var current: Set<String> = []
        for repository in workspace.repositories {
            for issue in workspace.issuesNeedingYou(in: repository.id) {
                let key = "\(repository.id)/\(issue.number)"
                current.insert(key)
                guard notified.insert(key).inserted else { continue }
                guard workspace.settings.notificationsEnabled else {
                    continue
                }
                await notifications.notify(
                    blockedIssue: issue,
                    repositoryID: repository.id,
                    repositoryName: repository.name
                )
            }
        }
        notified.formIntersection(current)
    }

    /// Poll interval, or until the rate limit resets if that is later.
    private func delay(for repositoryID: String) -> TimeInterval {
        if workspace.repositories.first(
            where: { $0.id == repositoryID }
        )?.isPlaceholder == true {
            return Self.placeholderRetry
        }
        let interval = TimeInterval(
            workspace.settings(for: repositoryID).pollInterval
        )
        if case .rateLimited(let until) = workspace.connection {
            let seconds = max(interval, until.timeIntervalSinceNow)
            logger.debug(
                """
                Rate limited; \(repositoryID, privacy: .public) waits \
                \(Int(seconds), privacy: .public)s
                """
            )
            return seconds
        }
        return interval
    }
}
