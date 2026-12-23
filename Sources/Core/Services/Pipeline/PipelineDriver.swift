import Foundation
import OSLog

/// Runs the engine's actions through the services. GitHub stays the truth;
/// `Workspace` is the mirror the screens read.
@MainActor
public final class PipelineDriver {
    private let workspace: Workspace
    private let github: any GitHubService
    private let runner: any AgentRunner
    private let worktrees: any WorktreeService
    private let runStore: any RunStore
    private let engine: any PipelineEngine
    private let prompts: PromptBuilder
    private let processedStore: ProcessedCommentStore
    private let writeSettings: @Sendable (URL) throws -> URL
    private let now: @Sendable () -> Date
    private let collaborators: (@MainActor (String) -> [String])?
    private let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "App",
        category: "PipelineDriver"
    )

    private var processed: Set<Int>?
    /// False when runs.json is unreadable and could not be moved aside:
    /// saving would overwrite it.
    private var runsWritable = true
    private var seeded: Set<String> = []
    /// Merged pull requests already cleaned up, as "owner/name#5".
    private var cleaned: Set<String> = []
    private var inFlight: Set<String> = []
    private var ticking: Set<String> = []
    /// Repositories whose finished run may still start its follow-up.
    private var deciding: Set<String> = []
    private var tasks: [UUID: Task<Void, Never>] = [:]
    /// When each repository's leftovers were last swept.
    private var lastSweep: [String: Date] = [:]
    private static let sweepInterval: TimeInterval = 600

    /// Called with the repository id after an agent run finished.
    public var onRunFinished: ((String) -> Void)?

    /// `writeSettings` writes the per-run permission settings for a worktree
    /// and returns the file. `collaborators` reads the sync's cached list.
    public init(
        workspace: Workspace,
        github: any GitHubService,
        runner: any AgentRunner,
        worktrees: any WorktreeService,
        runStore: any RunStore,
        paths: AppPaths,
        writeSettings: @escaping @Sendable (URL) throws -> URL,
        engine: any PipelineEngine = DefaultPipelineEngine(),
        prompts: PromptBuilder = PromptBuilder(),
        now: @escaping @Sendable () -> Date = { Date() },
        collaborators: (@MainActor (String) -> [String])? = nil
    ) {
        self.workspace = workspace
        self.github = github
        self.runner = runner
        self.worktrees = worktrees
        self.runStore = runStore
        self.processedStore = ProcessedCommentStore(
            url: paths.root.appending(path: "processed.json")
        )
        self.writeSettings = writeSettings
        self.engine = engine
        self.prompts = prompts
        self.now = now
        self.collaborators = collaborators
    }

    // MARK: Tick

    /// `cleanUpOnly` (while paused) only removes what merged pull requests
    /// left behind.
    public func tick(
        _ repository: Repository,
        cleanUpOnly: Bool = false
    ) async {
        // Seeding needs the comments loaded, or old ones would look new.
        guard workspace.syncedRepositories.contains(repository.id) else {
            logger.debug(
                """
                Skipping \(repository.id, privacy: .public): not synced yet
                """
            )
            return
        }
        guard workspace.settings(for: repository.id).localPath != nil else {
            logger.info(
                """
                Skipping \(repository.id, privacy: .public): \
                no local folder
                """
            )
            return
        }
        guard !deciding.contains(repository.id) else {
            logger.debug(
                """
                Skipping tick for \(repository.id, privacy: .public): \
                a finished run is deciding its follow-up
                """
            )
            return
        }
        guard ticking.insert(repository.id).inserted else {
            logger.debug(
                """
                Skipping tick for \(repository.id, privacy: .public): \
                a tick is already running
                """
            )
            return
        }
        defer { ticking.remove(repository.id) }
        if !cleanUpOnly {
            pruneQuestions(in: repository)
            await startManual(in: repository)
        }
        guard let processedIDs = await loadProcessed(for: repository) else {
            logger.error(
                """
                Skipping tick for \(repository.id, privacy: .public): \
                processed file not usable
                """
            )
            return
        }
        let snapshot = await makeSnapshot(repository, processed: processedIDs)
        logger.debug("Snapshot\n\(snapshot.logDescription, privacy: .public)")
        let actions = engine.actions(for: snapshot)
        if actions.isEmpty {
            logger.debug(
                "Tick \(repository.id, privacy: .public): no actions"
            )
        } else {
            let list = actions.map(\.logDescription).joined(separator: "; ")
            logger.info(
                """
                Tick \(repository.id, privacy: .public) \
                cleanUpOnly=\(cleanUpOnly, privacy: .public): \
                \(actions.count, privacy: .public) actions: \
                \(list, privacy: .public)
                """
            )
        }
        for action in actions {
            if cleanUpOnly {
                switch action {
                case .cleanUp, .retarget: break
                default: continue
                }
            }
            await execute(action, in: repository)
        }
        await sweepIfDue(in: repository)
    }

    /// Removes local leftovers of closed issues, at most once an interval.
    private func sweepIfDue(in repository: Repository) async {
        guard
            let localPath = workspace.settings(for: repository.id).localPath
        else { return }
        let current = now()
        if let last = lastSweep[repository.id],
            current.timeIntervalSince(last) < Self.sweepInterval
        {
            return
        }
        // Set before awaiting: a failed sweep is retried next interval.
        lastSweep[repository.id] = current
        var keeping = Set(
            (workspace.issues[repository.id] ?? [])
                .filter { !$0.status.isClosed }.map(\.number)
        )
        for run in workspace.runs
        where run.repositoryID == repository.id && run.state.isActive {
            if let number = run.issueNumber { keeping.insert(number) }
        }
        let prefix = "\(repository.id)#"
        for key in inFlight where key.hasPrefix(prefix) {
            if let number = Int(key.dropFirst(prefix.count)) {
                keeping.insert(number)
            }
        }
        do {
            let result = try await worktrees.sweep(
                repository,
                clone: URL(filePath: localPath),
                keeping: keeping
            )
            logger.info(
                """
                Sweep \(repository.id, privacy: .public): \
                removed \(result.removed, privacy: .public), \
                kept \(result.kept, privacy: .public)
                """
            )
        } catch {
            logger.error(
                """
                Sweep \(repository.id, privacy: .public) failed: \
                \(error.localizedDescription, privacy: .public)
                """
            )
        }
    }

    /// Waits for every started agent run to finish (tests, shutdown).
    public func waitForRuns() async {
        while let task = tasks.values.first { await task.value }
    }

    /// Drops questions that were answered: the issue is no longer blocked.
    private func pruneQuestions(in repository: Repository) {
        let before = workspace.questions.count
        workspace.questions.removeAll { question in
            guard question.repositoryID == repository.id else { return false }
            return !(issue(question.issueNumber, in: repository)?
                .isBlocked ?? false)
        }
        let removed = before - workspace.questions.count
        if removed > 0 {
            logger.debug(
                "Pruned \(removed, privacy: .public) answered questions"
            )
        }
    }

    /// Reads the processed file once; before that `processed` is `nil`.
    /// It stays `nil` when the file is unreadable and cannot be moved.
    private func loadProcessedFile() async {
        guard processed == nil else { return }
        switch await processedStore.load() {
        case .missing:
            logger.info("Processed file missing; starting empty")
            processed = []
        case .loaded(let stored):
            logger.info(
                """
                Processed file loaded: \
                \(stored.comments.count, privacy: .public) comments, \
                \(stored.cleaned.count, privacy: .public) cleaned
                """
            )
            processed = stored.comments
            cleaned = stored.cleaned
            // Older files: every repository known now was seeded.
            seeded = stored.seededRepositories
                ?? Set(workspace.repositories.map(\.id))
            if stored.seededRepositories == nil { await persist() }
        case .unreadable(let backup):
            logger.error(
                """
                Processed file unreadable; \
                moved aside=\(backup != nil, privacy: .public)
                """
            )
            warn(
                backup.map { PipelineText.processedUnreadable(backup: $0) }
                    ?? PipelineText.processedNotMoved
            )
            // Moved aside: start over like a first launch.
            if backup != nil { processed = [] }
        }
    }

    /// Nil when the processed file cannot be used yet.
    private func loadProcessed(
        for repository: Repository
    ) async -> Set<Int>? {
        await loadProcessedFile()
        guard var ids = processed else { return nil }
        if !seeded.contains(repository.id) {
            // First tick of this repository: old comments are history.
            ids.formUnion(
                (workspace.comments[repository.id] ?? [:]).values
                    .flatMap { $0 }.map(\.id)
            )
            ids.formUnion(
                (workspace.pullRequests[repository.id] ?? [])
                    .flatMap(\.feedback).map(\.id)
            )
            processed = ids
            seeded.insert(repository.id)
            await persist()
        }
        return ids
    }

    private func warn(_ text: String) {
        logger.error("Storage warning: \(text, privacy: .public)")
        workspace.storageWarning = [workspace.storageWarning, text]
            .compactMap { $0 }.joined(separator: "\n\n")
    }

    /// Never writes before the file was read, or it would be overwritten.
    private func persist() async {
        guard let processed else { return }
        await processedStore.save(
            processed,
            seededRepositories: seeded,
            cleaned: cleaned
        )
    }

    private func makeSnapshot(
        _ repository: Repository,
        processed: Set<Int>
    ) async -> PipelineSnapshot {
        let settings = workspace.settings(for: repository.id)
        return PipelineSnapshot(
            repository: repository,
            settings: settings,
            issues: workspace.issues[repository.id] ?? [],
            comments: workspace.comments[repository.id] ?? [:],
            pullRequests: workspace.pullRequests[repository.id] ?? [],
            runs: workspace.runs.filter { $0.repositoryID == repository.id },
            allowedUsers: await allowedUsers(settings, repository),
            processedCommentIDs: processed,
            cleanedPullRequests: cleanedPullRequests(in: repository),
            now: now(),
            cooldown: TimeInterval(workspace.settings.cooldownSeconds),
            usageBlocked: workspace.isOverUsageLimit
        )
    }

    private func cleanedPullRequests(
        in repository: Repository
    ) -> Set<Int> {
        let numbers = (workspace.pullRequests[repository.id] ?? [])
            .map(\.number)
        return Set(
            numbers.filter {
                cleaned.contains(cleanedKey($0, in: repository))
            }
        )
    }

    /// Pull request numbers are only unique within a repository.
    private func cleanedKey(
        _ number: Int,
        in repository: Repository
    ) -> String {
        "\(repository.id)#\(number)"
    }

    private func allowedUsers(
        _ settings: RepositorySettings,
        _ repository: Repository
    ) async -> Set<String> {
        switch settings.allowedUsers {
        case .list(let users):
            logger.debug(
                """
                Allowed users for \(repository.id, privacy: .public): \
                \(users.count, privacy: .public)
                """
            )
            return Set(users)
        case .collaborators:
            // The sync caches the list; ask GitHub only without one.
            if let collaborators {
                let list = collaborators(repository.id)
                logger.debug(
                    """
                    Allowed users for \(repository.id, privacy: .public): \
                    \(list.count, privacy: .public)
                    """
                )
                return Set(list)
            }
            do {
                let list = try await github.collaborators(in: repository)
                logger.debug(
                    """
                    Allowed users for \(repository.id, privacy: .public): \
                    \(list.count, privacy: .public)
                    """
                )
                return Set(list)
            } catch {
                // Empty set: nothing starts when we cannot tell who may.
                logger.error(
                    """
                    Collaborators failed: \
                    \(error.localizedDescription, privacy: .public)
                    """
                )
                return []
            }
        }
    }

    // MARK: Execute

    private func execute(
        _ action: PipelineAction,
        in repository: Repository
    ) async {
        logger.debug(
            "Execute \(action.logDescription, privacy: .public)"
        )
        do {
            switch action {
            case .startAgent(let role, let number, let task):
                _ = await startRun(repository, role, issue: number, task: task)
            case .setStatus(let number, let status):
                guard let issue = issue(number, in: repository) else { return }
                try await github.setStatus(status, of: issue)
                updateIssue(number, in: repository) { $0.status = status }
            case .addLabel(let number, let label):
                try await github.addLabel(label, to: number, in: repository)
                updateIssue(number, in: repository) {
                    if !$0.labels.contains(label) { $0.labels.append(label) }
                }
            case .removeLabel(let number, let label):
                try await github.removeLabel(
                    label,
                    from: number,
                    in: repository
                )
                updateIssue(number, in: repository) {
                    $0.labels.removeAll { $0 == label }
                }
            case .askUser(let question):
                addQuestion(question)
            case .stopRun(let id):
                await stop(id)
            case .markProcessed(let id):
                processed?.insert(id)
                await persist()
            case .retarget(let number, let base):
                try await github.updatePullRequestBase(
                    number,
                    base: base,
                    in: repository
                )
                updatePullRequest(number, in: repository) {
                    $0.baseBranch = base
                }
            case .cleanUp(let number, let pullRequest, let branch, let head):
                await cleanUp(
                    repository,
                    issue: number,
                    pullRequest: pullRequest,
                    branch: branch,
                    mergedHead: head
                )
            }
        } catch {
            logger.error(
                """
                Action \(action.logDescription, privacy: .public) failed: \
                \(error.localizedDescription, privacy: .public)
                """
            )
        }
    }

    private func cleanUp(
        _ repository: Repository,
        issue number: Int,
        pullRequest: Int,
        branch: String,
        mergedHead: String
    ) async {
        guard
            let localPath = workspace.settings(for: repository.id).localPath
        else { return }
        logger.info(
            """
            Cleaning up #\(number, privacy: .public) after merged PR \
            #\(pullRequest, privacy: .public)
            """
        )
        do throws(WorktreeError) {
            try await worktrees.cleanUp(
                repository,
                clone: URL(filePath: localPath),
                issue: number,
                branch: branch,
                mergedHead: mergedHead
            )
        } catch {
            logger.error(
                """
                Cleanup of PR #\(pullRequest, privacy: .public) failed: \
                \(error.localizedDescription, privacy: .public)
                """
            )
            // Work is never discarded, so asking again changes nothing.
            // Anything else is retried on the next tick.
            guard error == .unpushedWork || error == .notFound else { return }
        }
        cleaned.insert(cleanedKey(pullRequest, in: repository))
        await persist()
        logger.info("Cleaned PR #\(pullRequest, privacy: .public)")
    }

    private func issue(_ number: Int, in repository: Repository) -> Issue? {
        workspace.issues[repository.id]?.first { $0.number == number }
    }

    private func pullRequest(
        _ number: Int,
        in repository: Repository
    ) -> PullRequest? {
        workspace.pullRequests[repository.id]?.first { $0.number == number }
    }

    private func updateIssue(
        _ number: Int,
        in repository: Repository,
        _ change: (inout Issue) -> Void
    ) {
        guard
            let index = workspace.issues[repository.id]?
                .firstIndex(where: { $0.number == number })
        else { return }
        change(&workspace.issues[repository.id, default: []][index])
    }

    /// The parent's branch when the issue is stacked on an open pull
    /// request; nil for the default branch.
    private func stackBase(
        for issue: Int,
        in repository: Repository
    ) -> String? {
        let base = StackBase.branch(
            for: issue,
            stacks: workspace.settings(for: repository.id).stacks ?? [],
            pullRequests: workspace.pullRequests[repository.id] ?? [],
            defaultBranch: repository.defaultBranch
        )
        return base == repository.defaultBranch ? nil : base
    }

    /// The open pull request a stacked Code run builds on.
    private func stackParentPullRequest(
        for task: AgentTask,
        in repository: Repository
    ) -> Int? {
        guard
            case .code(_, _, let base?) = task,
            let parent = IssueBranch.issue(from: base)
        else { return nil }
        return StackBase.parentPullRequest(
            of: parent,
            in: workspace.pullRequests[repository.id] ?? []
        )?.number
    }

    private func updatePullRequest(
        _ number: Int,
        in repository: Repository,
        _ change: (inout PullRequest) -> Void
    ) {
        guard
            let index = workspace.pullRequests[repository.id]?
                .firstIndex(where: { $0.number == number })
        else { return }
        change(&workspace.pullRequests[repository.id, default: []][index])
    }

    private func addQuestion(_ question: Question) {
        let exists = workspace.questions.contains {
            $0.id == question.id && $0.kind == question.kind
                && $0.repositoryID == question.repositoryID
        }
        guard !exists else { return }
        workspace.questions.append(question)
        record(
            question.repositoryID,
            question.issueNumber,
            question.role,
            String(
                localized: "Pipeline.History.Asked",
                defaultValue: "Asked you a question"
            )
        )
    }

    private func record(
        _ repositoryID: String,
        _ issue: Int,
        _ role: AgentRole?,
        _ text: String
    ) {
        workspace.history[repositoryID, default: [:]][issue, default: []]
            .append(
                HistoryEvent(
                    id: UUID().uuidString,
                    role: role,
                    text: text,
                    date: now()
                )
            )
    }
}

// MARK: Agent runs

extension PipelineDriver {
    /// Starts the oldest Triage or Code run you asked for from a card, once
    /// nothing runs in the repository. Otherwise it stays queued; the end of
    /// the active run wakes the loop.
    private func startManual(in repository: Repository) async {
        guard workspace.activeRuns(in: repository.id).isEmpty else { return }
        guard !workspace.isOverUsageLimit else {
            logger.info("Manual start held back: usage over the limit")
            return
        }
        guard
            let index = workspace.manualStarts.firstIndex(
                where: { $0.repositoryID == repository.id }
            )
        else { return }
        let request = workspace.manualStarts.remove(at: index)
        let number = request.issueNumber
        logger.info(
            """
            Manual start \(String(describing: request.role), privacy: .public) \
            #\(number, privacy: .public)
            """
        )
        guard let issue = issue(number, in: repository) else {
            logger.info(
                "Manual start dropped: #\(number, privacy: .public) is gone"
            )
            return
        }
        guard
            !workspace.isPaused,
            !workspace.settings(for: repository.id).isPaused
        else {
            logger.info("Manual start dropped: paused")
            return
        }
        switch request.role {
        case .triage:
            _ = await startRun(
                repository,
                .triage,
                issue: number,
                task: .triageNew
            )
        case .code:
            if issue.status != .inProgress {
                await execute(
                    .setStatus(issue: number, .inProgress),
                    in: repository
                )
            }
            _ = await startRun(
                repository,
                .code,
                issue: number,
                task: .code(
                    brief: nil,
                    commentID: nil,
                    baseBranch: stackBase(for: number, in: repository)
                ),
                ignoresAttemptLimit: true
            )
        default:
            assertionFailure("Only Triage and Code start by hand")
        }
    }

    /// Picks up runs that were active when the app quit.
    public func resumeInterrupted() async {
        // A failed resume gives comments back, which needs the file.
        await loadProcessedFile()
        let loaded: [AgentRun]
        do {
            loaded = try await runStore.load()
        } catch {
            logger.error(
                """
                Load runs failed: \
                \(error.localizedDescription, privacy: .public)
                """
            )
            if case .unreadable(let backup) = error {
                warn(
                    backup.map { PipelineText.runsUnreadable(backup: $0) }
                        ?? PipelineText.runsNotMoved
                )
                if backup == nil { runsWritable = false }
            }
            return
        }
        let known = Set(loaded.map(\.id))
        // Restart every time limit before the first await, so a tick
        // cannot stop a run that is still waiting to be resumed.
        let resumedAt = now()
        let runs = loaded.map { run in
            var copy = run
            if copy.state.isActive { copy.resumedAt = resumedAt }
            return copy
        }
        workspace.runs = runs + workspace.runs.filter {
            !known.contains($0.id)
        }
        let active = runs.filter(\.state.isActive)
        let ids = active.map { $0.id.uuidString }.joined(separator: ", ")
        logger.info(
            """
            Loaded \(runs.count, privacy: .public) runs; \
            resuming \(active.count, privacy: .public): \
            \(ids, privacy: .public)
            """
        )
        guard !active.isEmpty else { return }
        await saveRuns()
        for run in active {
            await resume(run)
        }
    }

    private func resume(_ run: AgentRun) async {
        let notResumable = "The run could not be resumed."
        logger.info(
            """
            Resuming run \(run.id, privacy: .public) session \
            \(run.sessionID, privacy: .public) in \
            \(run.worktreePath ?? "none", privacy: .public)
            """
        )
        guard
            let repository = workspace.repositories.first(
                where: { $0.id == run.repositoryID }
            )
        else {
            logger.error(
                """
                Resume of run \(run.id, privacy: .public): repository \
                \(run.repositoryID, privacy: .public) missing
                """
            )
            await markFailed(run.id, notResumable)
            await release(run.task)
            return
        }
        guard let path = run.worktreePath else {
            logger.error(
                "Resume of run \(run.id, privacy: .public): no worktree"
            )
            await failResume(run, notResumable, in: repository)
            return
        }
        let worktree = URL(filePath: path)
        do {
            let settingsFile = try writeSettings(worktree)
            let request = AgentRunRequest(
                run: run,
                prompt: "Continue where you left off.",
                worktree: worktree,
                settingsFile: settingsFile,
                resume: true,
                timeLimit: timeLimit(for: repository),
                localGitDirectory: gitDirectory(for: repository)
            )
            launch(request, task: run.task, repository: repository)
        } catch {
            logger.error(
                """
                Resume of run \(run.id, privacy: .public) failed: \
                \(error.localizedDescription, privacy: .public)
                """
            )
            await failResume(
                run,
                error.localizedDescription,
                in: repository
            )
        }
    }

    /// Like `finish`: a Code run that failed gives its issue back to Todo.
    private func failResume(
        _ run: AgentRun,
        _ text: String,
        in repository: Repository
    ) async {
        logger.info(
            """
            Failing resume of run \(run.id, privacy: .public): \
            \(text, privacy: .public)
            """
        )
        await release(run.task)
        await markFailed(run.id, text)
        guard run.role == .code, let number = run.issueNumber else { return }
        await resetStatus(of: number, in: repository)
    }

    private func gitDirectory(for repository: Repository) -> URL? {
        workspace.settings(for: repository.id).localPath.map {
            URL(filePath: $0).appending(path: ".git")
        }
    }

    private func timeLimit(for repository: Repository) -> Duration {
        .seconds(workspace.settings(for: repository.id).timeLimitMinutes * 60)
    }

    /// True when the request was dealt with: the run launched, or the
    /// attempt limit applies and the user is asked. False otherwise.
    private func startRun(
        _ repository: Repository,
        _ role: AgentRole,
        issue number: Int,
        task: AgentTask,
        ignoresAttemptLimit: Bool = false
    ) async -> Bool {
        let roleText = String(describing: role)
        guard let issue = issue(number, in: repository) else {
            logger.info(
                """
                Not starting \(roleText, privacy: .public): \
                #\(number, privacy: .public) not found
                """
            )
            return false
        }
        let settings = workspace.settings(for: repository.id)
        let allowed = await allowedUsers(settings, repository)
        // One gate for every start; no await until the run is appended.
        guard !workspace.isPaused, !settings.isPaused else {
            logger.info(
                """
                Paused, not starting \(roleText, privacy: .public) for \
                #\(number, privacy: .public)
                """
            )
            return false
        }
        let key = "\(repository.id)#\(number)"
        let activeRun = workspace.runs.first {
            $0.repositoryID == repository.id && $0.issueNumber == number
                && $0.state.isActive
        }
        if let activeRun {
            logger.info(
                """
                Not starting \(roleText, privacy: .public) for \
                #\(number, privacy: .public): run \
                \(activeRun.id, privacy: .public) is active
                """
            )
            return false
        }
        guard inFlight.insert(key).inserted else {
            logger.info(
                """
                Not starting \(roleText, privacy: .public) for \
                #\(number, privacy: .public): a start is in flight
                """
            )
            return false
        }
        defer { inFlight.remove(key) }
        let repositoryRuns = workspace.runs.filter {
            $0.repositoryID == repository.id
        }
        let attempts: Int
        if role == .code {
            attempts = CodeAttempts.count(
                runs: repositoryRuns,
                issue: number,
                comments: workspace.comments[repository.id]?[number] ?? [],
                feedback: (workspace.pullRequests[repository.id] ?? [])
                    .filter { $0.issueNumber == number }
                    .flatMap(\.feedback),
                allowedUsers: allowed
            )
        } else {
            attempts = repositoryRuns.filter {
                $0.issueNumber == number && $0.role == role
            }.count
        }
        if role == .code && !ignoresAttemptLimit
            && attempts >= settings.attemptLimit
        {
            logger.info(
                """
                Attempt limit reached for #\(number, privacy: .public): \
                attempts=\(attempts, privacy: .public) \
                limit=\(settings.attemptLimit, privacy: .public) \
                alreadyBlocked=\(issue.isBlocked, privacy: .public)
                """
            )
            guard !issue.isBlocked else { return true }
            await ask(
                issue,
                id: number,
                role: .code,
                prompt: PipelineText.attemptLimit(issue: number),
                in: repository
            )
            return true
        }
        let runID = UUID()
        let branch = IssueBranch.name(for: number)
        var run = AgentRun(
            id: runID,
            repositoryID: repository.id,
            issueNumber: number,
            role: role,
            model: settings.model(for: role),
            state: .running,
            sessionID: UUID(),
            attempt: attempts + 1,
            startedAt: now(),
            branch: branch,
            summary: "",
            task: task
        )
        guard let localPath = settings.localPath else {
            logger.info(
                """
                Not starting \(roleText, privacy: .public) for \
                #\(number, privacy: .public): no local folder for \
                \(repository.id, privacy: .public)
                """
            )
            return false
        }
        do {
            logger.info(
                """
                Starting \(roleText, privacy: .public) \
                #\(number, privacy: .public) \
                attempt \(run.attempt, privacy: .public) \
                run \(runID, privacy: .public) \
                task \(task.logDescription, privacy: .public)
                """
            )
            let prepareStart = ContinuousClock.now
            let worktree = try await worktrees.prepare(
                repository,
                clone: URL(filePath: localPath),
                issue: number,
                branch: branch,
                base: task.baseBranch ?? repository.defaultBranch
            )
            let prepareMs = Int(
                (ContinuousClock.now - prepareStart) / .milliseconds(1)
            )
            logger.info(
                """
                Worktree for run \(runID, privacy: .public) at \
                \(worktree.path, privacy: .public) in \
                \(prepareMs, privacy: .public)ms
                """
            )
            run.worktreePath = worktree.path
            let text = await context(for: task, in: repository, issue)
            let settingsFile = try writeSettings(worktree)
            let request = AgentRunRequest(
                run: run,
                prompt: prompts.prompt(
                    role: role,
                    task: task,
                    issue: issue,
                    repository: repository,
                    runID: runID,
                    context: text,
                    settings: settings,
                    stackParentPullRequest: stackParentPullRequest(
                        for: task,
                        in: repository
                    )
                ),
                worktree: worktree,
                settingsFile: settingsFile,
                resume: false,
                timeLimit: timeLimit(for: repository),
                localGitDirectory: gitDirectory(for: repository)
            )
            workspace.runs.append(run)
            await saveRuns()
            record(
                repository.id,
                number,
                role,
                String(
                    localized: "Pipeline.History.Started",
                    defaultValue: "Started \(role.name)"
                )
            )
            // Handled from here on; a failed run gives the ids back.
            processed?.formUnion(task.commentIDs)
            await persist()
            logger.info(
                "Run \(runID, privacy: .public) saved; launching"
            )
            launch(request, task: task, repository: repository)
            return true
        } catch {
            logger.error(
                """
                Start of run \(runID, privacy: .public) failed: \
                \(error.localizedDescription, privacy: .public)
                """
            )
            run.state = .failed
            run.endedAt = now()
            run.summary = error.localizedDescription
            workspace.runs.append(run)
            await saveRuns()
            if role == .code { await resetStatus(of: number, in: repository) }
            return false
        }
    }

    /// Makes the task's comments pending again, so that they are retried.
    private func release(_ task: AgentTask?) async {
        guard let ids = task?.commentIDs, !ids.isEmpty else { return }
        logger.info("Released comments \(ids, privacy: .public)")
        processed?.subtract(ids)
        await persist()
    }

    /// A Code run that did not finish leaves the issue In progress; put it
    /// back so the attempt limit decides about a retry.
    private func resetStatus(
        of number: Int,
        in repository: Repository
    ) async {
        guard issue(number, in: repository)?.status == .inProgress else {
            return
        }
        logger.info("Reset #\(number, privacy: .public) to Todo")
        await execute(.setStatus(issue: number, .todo), in: repository)
    }

    /// Untrusted text the prompt quotes: a comment or review feedback.
    private func context(
        for task: AgentTask,
        in repository: Repository,
        _ issue: Issue
    ) async -> String? {
        switch task {
        case .triageComment(let id), .answerComment(let id):
            return workspace.comments[repository.id]?[issue.number]?
                .first { $0.id == id }?.body
        case .prFeedback(let number, _, let ids):
            let items = (workspace.pullRequests[repository.id] ?? [])
                .first { $0.number == number }?.feedback
                .filter { ids.contains($0.id) } ?? []
            guard !items.isEmpty else { return nil }
            return items.map { item in
                var head = "[comment \(item.id)] \(item.author)"
                if let path = item.path {
                    head += " on \(path):"
                        + (item.line.map(String.init) ?? "?")
                }
                return head + ":\n" + item.body
            }.joined(separator: "\n\n")
        case .triageNew, .code, .fixConflicts:
            return nil
        }
    }

    private func launch(
        _ request: AgentRunRequest,
        task: AgentTask?,
        repository: Repository
    ) {
        let id = request.run.id
        logger.info(
            """
            Launch run \(id, privacy: .public) \
            resume=\(request.resume, privacy: .public)
            """
        )
        tasks[id] = Task { [self] in
            await consume(request, task: task, repository: repository)
            logger.info(
                """
                Run \(id, privacy: .public) done; waking loop for \
                \(repository.id, privacy: .public)
                """
            )
            tasks[id] = nil
            onRunFinished?(repository.id)
        }
    }

    private func consume(
        _ request: AgentRunRequest,
        task: AgentTask?,
        repository: Repository
    ) async {
        var outcome: AgentOutcome?
        var sessionID = request.run.sessionID
        for await event in await runner.start(request) {
            switch event {
            case .started(let id):
                sessionID = id
                logger.info(
                    """
                    Run \(request.run.id, privacy: .public) session \
                    \(id, privacy: .public)
                    """
                )
                if let index = workspace.runs.firstIndex(
                    where: { $0.id == request.run.id }
                ) {
                    workspace.runs[index].sessionID = id
                    await saveRuns()
                } else {
                    logger.error(
                        """
                        Run \(request.run.id, privacy: .public) not found \
                        in workspace on start
                        """
                    )
                }
            case .log(let entry):
                workspace.logs[sessionID, default: []].append(entry)
            case .finished(let result):
                outcome = result
                logger.info(
                    """
                    Run \(request.run.id, privacy: .public) outcome \
                    exit=\(result.exitCode, privacy: .public) \
                    timedOut=\(result.timedOut, privacy: .public) \
                    result=\(result.resultText.count, privacy: .public) chars
                    """
                )
            }
        }
        if outcome == nil {
            logger.error(
                """
                Run \(request.run.id, privacy: .public) stream ended \
                without an outcome
                """
            )
        }
        await finish(request.run, outcome, task: task, repository: repository)
    }

    private func finish(
        _ started: AgentRun,
        _ outcome: AgentOutcome?,
        task: AgentTask?,
        repository: Repository
    ) async {
        guard
            let index = workspace.runs.firstIndex(where: {
                $0.id == started.id
            })
        else {
            logger.error(
                """
                Finish: run \(started.id, privacy: .public) not found \
                in workspace
                """
            )
            return
        }
        var run = workspace.runs[index]
        // A tick in between must not take the follow-up's place.
        deciding.insert(repository.id)
        defer { deciding.remove(repository.id) }
        let stoppedByUser =
            run.state == .stopped && run.stopReason == .user
        if run.state != .stopped {
            switch outcome {
            case .none:
                run.state = .failed
            case .some(let result) where result.timedOut:
                run.state = .stopped
                run.stopReason = .timeLimit
            case .some(let result):
                run.state = result.exitCode == 0 ? .succeeded : .failed
            }
        }
        let issueText = run.issueNumber.map { "#\($0)" } ?? "none"
        let stopText = run.stopReason.map { String(describing: $0) } ?? "none"
        logger.info(
            """
            Finish run \(run.id, privacy: .public) \
            role=\(String(describing: run.role), privacy: .public) \
            issue=\(issueText, privacy: .public) \
            state=\(String(describing: run.state), privacy: .public) \
            stop=\(stopText, privacy: .public) \
            stoppedByUser=\(stoppedByUser, privacy: .public) \
            task=\(task?.logDescription ?? "none", privacy: .public)
            """
        )
        // Before the failed state is saved: quitting in between must not
        // lose the ids. A run the user stopped counts as handled.
        if run.state != .succeeded && !stoppedByUser {
            await release(task)
        }
        run.endedAt = now()
        let firstLine = (outcome?.resultText ?? "")
            .split(separator: "\n").first ?? ""
        run.summary = String(firstLine.prefix(200))
        workspace.runs[index] = run
        await saveRuns()
        if run.role == .code, let number = run.issueNumber,
            run.state != .succeeded
        {
            if stoppedByUser {
                // Do not restart a run the user stopped.
                await execute(
                    .addLabel(issue: number, IssueLabel.blocked),
                    in: repository
                )
            } else {
                await resetStatus(of: number, in: repository)
            }
        }
        guard run.state == .succeeded else { return }
        await removeWorktree(of: run)
        guard let number = run.issueNumber, let text = outcome?.resultText
        else { return }
        logger.info(
            """
            Run \(run.id, privacy: .public) follow-up for \
            \(task?.logDescription ?? "none", privacy: .public)
            """
        )
        if run.role == .triage {
            await markReadyIfUnblocked(number, in: repository)
        }
        switch task {
        case .triageComment(let commentID):
            await applyDecision(
                text,
                commentID: commentID,
                issue: number,
                run: run,
                in: repository
            )
        case .prFeedback(let number, _, let ids):
            await postReplies(
                text,
                run: run,
                pullRequest: number,
                commentIDs: ids,
                in: repository
            )
        default:
            break
        }
    }

    /// Safeguard after a succeeded Triage run: an open issue whose analysis
    /// has no blocking question, and that is neither `blocked` nor `ready`,
    /// gets `ready`, so it cannot be stranded when the agent forgot the label.
    private func markReadyIfUnblocked(
        _ number: Int,
        in repository: Repository
    ) async {
        do {
            let page = try await github.issues(in: repository, etag: nil)
            if let fresh = page.issues?.first(where: { $0.number == number }) {
                updateIssue(number, in: repository) {
                    $0.labels = fresh.labels
                    $0.body = fresh.body
                }
            }
        } catch {
            logger.error(
                """
                Refresh before ready check failed: \
                \(error.localizedDescription, privacy: .public)
                """
            )
            return
        }
        guard
            let issue = issue(number, in: repository),
            !issue.isBlocked,
            !issue.isReady,
            AnalysisBlocking.isUnblocked(body: issue.body)
        else { return }
        logger.info(
            """
            Adding ready to #\(number, privacy: .public): analysis unblocked
            """
        )
        await execute(
            .addLabel(issue: number, IssueLabel.ready),
            in: repository
        )
    }

    /// Posts `PM-REPLY` lines as thread replies. Only ids the run was
    /// given, and only review-thread comments (they have a path).
    private func postReplies(
        _ text: String,
        run: AgentRun,
        pullRequest number: Int,
        commentIDs: [Int],
        in repository: Repository
    ) async {
        let feedback = (workspace.pullRequests[repository.id] ?? [])
            .first { $0.number == number }?.feedback ?? []
        let replies = ReviewReplyParser.replies(in: text)
        logger.info(
            """
            Posting \(replies.count, privacy: .public) replies on PR \
            #\(number, privacy: .public)
            """
        )
        for id in replies.keys.sorted() {
            guard
                let reply = replies[id], !reply.isEmpty,
                commentIDs.contains(id),
                feedback.contains(where: { $0.id == id && $0.path != nil })
            else {
                let reason = commentIDs.contains(id)
                    ? "not a review-thread comment" : "not in run's ids"
                logger.info(
                    """
                    Skipping reply to comment \(id, privacy: .public): \
                    \(reason, privacy: .public)
                    """
                )
                continue
            }
            do {
                try await github.replyToReviewComment(
                    AgentMarker(role: .code, runID: run.id).stamp(reply),
                    commentID: id,
                    pullRequest: number,
                    in: repository
                )
            } catch {
                logger.error(
                    """
                    Reply failed: \
                    \(error.localizedDescription, privacy: .public)
                    """
                )
            }
        }
    }

    /// Acts on the `PM-DECISION:` line that ends a Triage comment run.
    private func applyDecision(
        _ text: String,
        commentID: Int,
        issue number: Int,
        run: AgentRun,
        in repository: Repository
    ) async {
        let prefix = "PM-DECISION:"
        let lines = text.split(
            separator: "\n",
            omittingEmptySubsequences: false
        ).map(String.init)
        let decision = lines.last {
            $0.trimmingCharacters(in: .whitespaces).hasPrefix(prefix)
        }?.trimmingCharacters(in: .whitespaces).dropFirst(prefix.count)
            .trimmingCharacters(in: .whitespaces).lowercased()
        let brief = lines.filter {
            !$0.trimmingCharacters(in: .whitespaces).hasPrefix(prefix)
        }.joined(separator: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        logger.info(
            """
            Triage run \(run.id, privacy: .public) decision for \
            #\(number, privacy: .public): \
            \(decision ?? "none", privacy: .public) \
            (brief \(brief.count, privacy: .public) chars)
            """
        )
        switch decision {
        case "answer":
            let task = AgentTask.answerComment(commentID: commentID)
            let handled = await startRun(
                repository,
                .comment,
                issue: number,
                task: task
            )
            if !handled {
                logger.info(
                    """
                    Follow-up for #\(number, privacy: .public) not started; \
                    comment \(commentID, privacy: .public) released
                    """
                )
                await release(task)
            }
        case "code":
            let task = AgentTask.code(
                brief: brief,
                commentID: commentID,
                baseBranch: stackBase(for: number, in: repository)
            )
            if let other = blockingPullRequest(for: number, in: repository) {
                await explainOtherPullRequest(
                    other,
                    issue: number,
                    run: run,
                    in: repository
                )
                return
            }
            let handled = await startRun(
                repository,
                .code,
                issue: number,
                task: task
            )
            if !handled {
                logger.info(
                    """
                    Follow-up for #\(number, privacy: .public) not started; \
                    comment \(commentID, privacy: .public) released
                    """
                )
                await release(task)
            }
        default:
            logger.error(
                """
                Triage run \(run.id, privacy: .public) gave no usable \
                decision (result \(text.count, privacy: .public) chars)
                """
            )
            if let issue = issue(number, in: repository), !issue.isBlocked {
                await ask(
                    issue,
                    id: commentID,
                    role: .triage,
                    prompt: PipelineText.noDecision(issue: number),
                    in: repository
                )
            }
        }
    }

    /// An open pull request for the issue that is not on the app's own
    /// branch: starting Code would open a competing one.
    private func blockingPullRequest(
        for number: Int,
        in repository: Repository
    ) -> PullRequest? {
        let open = (workspace.pullRequests[repository.id] ?? []).filter {
            $0.issueNumber == number && $0.state == .open
        }
        let own = IssueBranch.name(for: number)
        guard !open.contains(where: {
            $0.headBranch == own && !$0.isFromFork
        }) else { return nil }
        return open.first
    }

    private func explainOtherPullRequest(
        _ other: PullRequest,
        issue number: Int,
        run: AgentRun,
        in repository: Repository
    ) async {
        let text = PipelineText.otherPullRequest(
            number: other.number,
            branch: other.headBranch
        )
        logger.info(
            """
            Posting explanation about other PR \
            #\(other.number, privacy: .public) on \
            #\(number, privacy: .public)
            """
        )
        do {
            let comment = try await github.postComment(
                AgentMarker(role: .triage, runID: run.id).stamp(text),
                on: number,
                in: repository
            )
            workspace.comments[repository.id, default: [:]][
                number,
                default: []
            ].append(comment)
        } catch {
            logger.error(
                """
                Comment failed: \
                \(error.localizedDescription, privacy: .public)
                """
            )
        }
    }

    private func ask(
        _ issue: Issue,
        id: Int,
        role: AgentRole,
        prompt: String,
        in repository: Repository
    ) async {
        await execute(
            .askUser(
                Question(
                    id: id,
                    repositoryID: repository.id,
                    issueNumber: issue.number,
                    role: role,
                    prompt: prompt,
                    options: [],
                    kind: .answer
                )
            ),
            in: repository
        )
        await execute(
            .addLabel(issue: issue.number, IssueLabel.blocked),
            in: repository
        )
    }

    private func removeWorktree(of run: AgentRun) async {
        guard let path = run.worktreePath else { return }
        let url = URL(filePath: path)
        do {
            let unpushed = try await worktrees.hasUnpushedWork(at: url)
            guard !unpushed else {
                logger.info(
                    """
                    Worktree kept, unpushed work: \
                    \(path, privacy: .public)
                    """
                )
                return
            }
            try await worktrees.remove(at: url, discardingWork: false)
        } catch {
            logger.error(
                """
                Worktree cleanup failed: \
                \(error.localizedDescription, privacy: .public)
                """
            )
        }
    }

    /// Only the engine's time-limit rule stops runs through here.
    private func stop(_ id: UUID) async {
        let before = workspace.runs.first { $0.id == id }
            .map { String(describing: $0.state) } ?? "unknown"
        logger.info(
            """
            Stopping run \(id, privacy: .public) for the time limit \
            (state was \(before, privacy: .public))
            """
        )
        // Mark it first: `finish` may run before `runner.stop` returns.
        // A run that is no longer active keeps its state and reason.
        if let index = workspace.runs.firstIndex(where: { $0.id == id }),
            workspace.runs[index].state.isActive
        {
            workspace.runs[index].state = .stopped
            workspace.runs[index].stopReason = .timeLimit
            workspace.runs[index].endedAt = now()
        }
        await runner.stop(runID: id)
        await saveRuns()
    }

    private func markFailed(_ id: UUID, _ text: String) async {
        guard let index = workspace.runs.firstIndex(where: { $0.id == id })
        else { return }
        workspace.runs[index].state = .failed
        workspace.runs[index].endedAt = now()
        workspace.runs[index].summary = text
        logger.info(
            """
            Marked run \(id, privacy: .public) failed: \
            \(text, privacy: .public)
            """
        )
        await saveRuns()
    }

    private func saveRuns() async {
        guard runsWritable else {
            logger.error("Not saving runs: the run file is unreadable")
            return
        }
        do {
            try await runStore.save(workspace.runs)
            logger.debug(
                "Saved \(self.workspace.runs.count, privacy: .public) runs"
            )
        } catch {
            logger.error(
                """
                Save runs failed: \
                \(error.localizedDescription, privacy: .public)
                """
            )
        }
    }
}
