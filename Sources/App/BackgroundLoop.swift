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
        }
    ) {
        self.workspace = workspace
        self.sync = sync
        self.driver = driver
        self.notifications = notifications
        self.sleep = sleep
        driver.onRunFinished = { [weak self] id in
            self?.wake(repositoryID: id)
        }
    }

    private static let placeholderRetry: TimeInterval = 5

    /// Starts loops for new repositories and stops those that were removed.
    /// Call it after the tracked repositories change.
    public func reconcile() {
        let tracked = Set(workspace.repositories.map(\.id))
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
                    await self.iterate(repositoryID: id)
                    if self.wakePending.remove(id) != nil { continue }
                    let delay = self.delay(for: id)
                    self.sleeping.insert(id)
                    do {
                        try await self.sleep(.seconds(delay))
                    } catch {
                        return
                    }
                    self.sleeping.remove(id)
                }
            }
        }
    }

    public func stop() {
        tasks.values.forEach { $0.cancel() }
        tasks = [:]
        sleeping = []
        wakePending = []
    }

    /// Runs the next pass now, so the next issue starts as soon as an
    /// agent run ends instead of after the poll interval.
    public func wake(repositoryID: String) {
        guard tasks[repositoryID] != nil else { return }
        guard sleeping.remove(repositoryID) != nil else {
            wakePending.insert(repositoryID)
            return
        }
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
        else { return }
        if repository.isPlaceholder {
            repository = await sync.resolvePlaceholder(repository)
            // GitHub may answer with another id (renamed or other case).
            guard repository.id == repositoryID else { return reconcile() }
            guard isTracked(repository) else { return }
        }
        await sync.refreshAccountIfNeeded()
        await sync.refresh(repository)
        guard isTracked(repository) else { return }
        let isPaused = workspace.isPaused
            || workspace.settings(for: repository.id).isPaused
        if repository.isPlaceholder {
            logger.info("Skipping pipeline: repository not loaded yet")
        } else {
            // Paused repositories still clean up after merged pull requests.
            await driver.tick(repository, cleanUpOnly: isPaused)
        }
        await notifyNewQuestions()
        await notifications.setBadge(workspace.questionCount)
    }

    private func isTracked(_ repository: Repository) -> Bool {
        workspace.repositories.contains { $0.id == repository.id }
    }

    private func notifyNewQuestions() async {
        for question in workspace.questions {
            let key = "\(question.repositoryID)/\(question.issueNumber)/"
                + "\(question.id)/\(String(describing: question.kind))"
            guard notified.insert(key).inserted else { continue }
            guard workspace.settings.notificationsEnabled else { continue }
            let name = workspace.repositories.first {
                $0.id == question.repositoryID
            }?.name ?? question.repositoryID
            await notifications.notify(question: question, repositoryName: name)
        }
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
            return max(interval, until.timeIntervalSinceNow)
        }
        return interval
    }
}
