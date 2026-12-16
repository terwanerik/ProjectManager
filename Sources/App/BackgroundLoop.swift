import Foundation
import OSLog

/// One polling task per tracked repository: sync GitHub, Actions and the
/// runner into the `Workspace`, let the pipeline act, then notify.
@MainActor
public final class BackgroundLoop {
    private let workspace: Workspace
    private let sync: GitHubSync
    private let actions: any ActionsService
    private let runner: any RunnerService
    private let driver: PipelineDriver
    private let notifications: any NotificationService
    private let sleep: @Sendable (Duration) async throws -> Void
    private var tasks: [String: Task<Void, Never>] = [:]
    private var notified: Set<String> = []
    private let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "App",
        category: "BackgroundLoop"
    )

    public init(
        workspace: Workspace,
        sync: GitHubSync,
        actions: any ActionsService,
        runner: any RunnerService,
        driver: PipelineDriver,
        notifications: any NotificationService,
        sleep: @escaping @Sendable (Duration) async throws -> Void = {
            try await Task.sleep(for: $0)
        }
    ) {
        self.workspace = workspace
        self.sync = sync
        self.actions = actions
        self.runner = runner
        self.driver = driver
        self.notifications = notifications
        self.sleep = sleep
    }

    /// Starts loops for new repositories and stops those that were removed.
    /// Call it after the tracked repositories change.
    public func reconcile() {
        let tracked = Set(workspace.repositories.map(\.id))
        for (id, task) in tasks where !tracked.contains(id) {
            task.cancel()
            tasks[id] = nil
        }
        for id in tracked where tasks[id] == nil {
            tasks[id] = Task { [weak self] in
                while !Task.isCancelled {
                    guard let self else { return }
                    await self.iterate(repositoryID: id)
                    let delay = self.delay(for: id)
                    do {
                        try await self.sleep(.seconds(delay))
                    } catch {
                        return
                    }
                }
            }
        }
    }

    public func stop() {
        tasks.values.forEach { $0.cancel() }
        tasks = [:]
    }

    /// One pass for a repository; never throws.
    public func iterate(repositoryID: String) async {
        guard
            let repository = workspace.repositories.first(
                where: { $0.id == repositoryID }
            )
        else { return }
        await sync.refresh(repository)
        await refreshActions(repository)
        workspace.runnerStates[repository.id] =
            await runner.state(for: repository)
        let isPaused = workspace.isPaused
            || workspace.settings(for: repository.id).isPaused
        if repository.isPlaceholder {
            logger.info("Skipping pipeline: repository not loaded yet")
        } else if !isPaused {
            await driver.tick(repository)
        }
        await notifyNewQuestions()
        await notifications.setBadge(workspace.questionCount)
    }

    private func refreshActions(_ repository: Repository) async {
        do {
            workspace.workflowRuns[repository.id] = try await actions.runs(
                in: repository
            )
            workspace.workflows[repository.id] = try await actions.workflows(
                in: repository
            )
        } catch {
            logger.error("Actions failed: \(error.localizedDescription)")
        }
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
        let interval = TimeInterval(
            workspace.settings(for: repositoryID).pollInterval
        )
        if case .rateLimited(let until) = workspace.connection {
            return max(interval, until.timeIntervalSinceNow)
        }
        return interval
    }
}
