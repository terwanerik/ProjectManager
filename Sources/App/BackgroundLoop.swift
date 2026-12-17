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
    private let now: () -> Date
    private var tasks: [String: Task<Void, Never>] = [:]
    private var runnerTasks: [String: Task<Void, Never>] = [:]
    private var retries: [String: Retry] = [:]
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
        },
        now: @escaping () -> Date = { Date() }
    ) {
        self.now = now
        self.workspace = workspace
        self.sync = sync
        self.actions = actions
        self.runner = runner
        self.driver = driver
        self.notifications = notifications
        self.sleep = sleep
    }

    /// A failed runner start: wait until `date`, then retry; the wait
    /// doubles on every failure.
    private struct Retry {
        let date: Date
        let wait: TimeInterval
        let message: String
    }

    private static let firstRetryWait: TimeInterval = 60
    private static let longestRetryWait: TimeInterval = 30 * 60

    /// Starts loops for new repositories and stops those that were removed.
    /// Call it after the tracked repositories change.
    public func reconcile() {
        let tracked = Set(workspace.repositories.map(\.id))
        for (id, task) in tasks where !tracked.contains(id) {
            task.cancel()
            tasks[id] = nil
        }
        for (id, task) in runnerTasks where !tracked.contains(id) {
            task.cancel()
            runnerTasks[id] = nil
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
        runnerTasks.values.forEach { $0.cancel() }
        runnerTasks = [:]
    }

    /// The runner start in flight for a repository; tests await it.
    public func runnerTask(for repositoryID: String) -> Task<Void, Never>? {
        runnerTasks[repositoryID]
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
        // First, so the runner does not wait for a whole sync.
        await manageRunner(repository)
        guard isTracked(repository) else { return }
        await sync.refresh(repository)
        guard isTracked(repository) else { return }
        await refreshActions(repository)
        guard isTracked(repository) else { return }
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
            let runs = try await actions.runs(in: repository)
            guard isTracked(repository) else { return }
            workspace.workflowRuns[repository.id] = runs
            let workflows = try await actions.workflows(in: repository)
            guard isTracked(repository) else { return }
            workspace.workflows[repository.id] = workflows
        } catch {
            logger.error("Actions failed: \(error.localizedDescription)")
        }
    }

    private func isTracked(_ repository: Repository) -> Bool {
        workspace.repositories.contains { $0.id == repository.id }
    }

    /// Starts the runner of a private repository in the background while
    /// it is enabled (an install can take minutes), stops it otherwise,
    /// and publishes its state.
    private func manageRunner(_ repository: Repository) async {
        let id = repository.id
        let eligible = !repository.isPlaceholder && repository.isPrivate
        if eligible, workspace.settings(for: id).runnerEnabled {
            startEnsuring(repository)
        } else if eligible {
            switch await runner.state(for: repository) {
            case .idle, .busy: await runner.stop(for: repository)
            default: break
            }
        }
        await publishRunnerState(repository)
    }

    private func publishRunnerState(_ repository: Repository) async {
        let id = repository.id
        var state = await runner.state(for: repository)
        if state == .notInstalled, let retry = retries[id] {
            state = .failed(message: retry.message)
        }
        guard isTracked(repository), !Task.isCancelled else { return }
        workspace.runnerStates[id] = state
    }

    private func startEnsuring(_ repository: Repository) {
        let id = repository.id
        guard runnerTasks[id] == nil else { return }
        if let retry = retries[id], now() < retry.date { return }
        runnerTasks[id] = Task { [weak self] in
            await self?.ensureRunner(repository)
        }
    }

    private func ensureRunner(_ repository: Repository) async {
        let id = repository.id
        do {
            try await runner.ensureRunning(for: repository)
            retries[id] = nil
        } catch {
            let wait = min(
                (retries[id]?.wait ?? Self.firstRetryWait / 2) * 2,
                Self.longestRetryWait
            )
            retries[id] = Retry(
                date: now().addingTimeInterval(wait),
                wait: wait,
                message: error.localizedDescription
            )
            logger.error("Runner failed: \(error.localizedDescription)")
        }
        await publishRunnerState(repository)
        if !Task.isCancelled { runnerTasks[id] = nil }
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
