import Foundation
import OSLog

/// Runs the engine's actions through the services. GitHub stays the truth;
/// `Workspace` is the mirror the screens read.
@MainActor
public final class PipelineDriver {
    private let workspace: Workspace
    private let github: any GitHubService
    private let actions: any ActionsService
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
    private var seeded: Set<String> = []
    private var inFlight: Set<String> = []
    private var ticking: Set<String> = []
    /// Repositories whose finished run may still start its follow-up.
    private var deciding: Set<String> = []
    private var tasks: [UUID: Task<Void, Never>] = [:]

    /// `writeSettings` writes the per-run sandbox settings for a worktree
    /// and returns the file. `collaborators` reads the sync's cached list.
    public init(
        workspace: Workspace,
        github: any GitHubService,
        actions: any ActionsService,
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
        self.actions = actions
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

    public func tick(_ repository: Repository) async {
        // Seeding needs the comments loaded, or old ones would look new.
        guard workspace.syncedRepositories.contains(repository.id) else {
            logger.debug("Skipping \(repository.id): not synced yet")
            return
        }
        guard workspace.settings(for: repository.id).localPath != nil else {
            logger.info("Skipping \(repository.id): no local folder")
            return
        }
        guard !deciding.contains(repository.id) else { return }
        guard ticking.insert(repository.id).inserted else { return }
        defer { ticking.remove(repository.id) }
        pruneQuestions(in: repository)
        let processedIDs = await loadProcessed(for: repository)
        let snapshot = await makeSnapshot(repository, processed: processedIDs)
        for action in engine.actions(for: snapshot) {
            await execute(action, in: repository)
        }
    }

    /// Waits for every started agent run to finish (tests, shutdown).
    public func waitForRuns() async {
        while let task = tasks.values.first { await task.value }
    }

    /// Drops questions that were answered: the issue is no longer blocked,
    /// or the workflow change is approved.
    private func pruneQuestions(in repository: Repository) {
        let approved = workspace.settings(for: repository.id).approvedChanges
        workspace.questions.removeAll { question in
            guard question.repositoryID == repository.id else { return false }
            switch question.kind {
            case .answer:
                return !(issue(question.issueNumber, in: repository)?
                    .isBlocked ?? false)
            case .approval(let number, let sha):
                return approved.contains("\(number)@\(sha)")
            }
        }
    }

    private func loadProcessed(for repository: Repository) async -> Set<Int> {
        if processed == nil {
            if let stored = await processedStore.load() {
                processed = stored.comments
                // Older files: every repository known now was seeded.
                seeded = stored.seededRepositories
                    ?? Set(workspace.repositories.map(\.id))
                if stored.seededRepositories == nil { await persist() }
            } else {
                processed = []
            }
        }
        var ids = processed ?? []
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
            // Old failed publish runs must not file issues now.
            ids.formUnion(
                (workspace.workflowRuns[repository.id] ?? [])
                    .filter {
                        ActionsMapping.isPublish(
                            ActionsMapping.fileName(of: $0.workflowPath)
                        ) && $0.conclusion == .failure
                    }
                    .map(\.id)
            )
            processed = ids
            seeded.insert(repository.id)
            await persist()
        }
        return ids
    }

    private func persist() async {
        await processedStore.save(
            processed ?? [],
            seededRepositories: seeded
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
            workflowRuns: workspace.workflowRuns[repository.id] ?? [],
            allowedUsers: await allowedUsers(settings, repository),
            processedCommentIDs: processed,
            now: now(),
            cooldown: TimeInterval(workspace.settings.cooldownSeconds)
        )
    }

    private func allowedUsers(
        _ settings: RepositorySettings,
        _ repository: Repository
    ) async -> Set<String> {
        switch settings.allowedUsers {
        case .list(let users):
            return Set(users)
        case .collaborators:
            // The sync caches the list; ask GitHub only without one.
            if let collaborators {
                return Set(collaborators(repository.id))
            }
            do {
                return Set(try await github.collaborators(in: repository))
            } catch {
                // Empty set: nothing starts when we cannot tell who may.
                logger.error(
                    "Collaborators failed: \(error.localizedDescription)"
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
        do {
            switch action {
            case .startAgent(let role, let number, let task):
                await startRun(repository, role, issue: number, task: task)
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
            case .dispatchWorkflow(let role, let number):
                try await dispatch(role, pullRequest: number, in: repository)
            case .setReadyForReview(let number):
                guard let pr = pullRequest(number, in: repository) else {
                    return
                }
                try await github.setReadyForReview(pr)
                updatePullRequest(number, in: repository) { $0.isDraft = false }
            case .convertToDraft(let number):
                guard let pr = pullRequest(number, in: repository) else {
                    return
                }
                try await github.convertToDraft(pr)
                updatePullRequest(number, in: repository) { $0.isDraft = true }
            case .askUser(let question):
                addQuestion(question)
            case .stopRun(let id):
                await stop(id)
            case .markProcessed(let id):
                processed?.insert(id)
                await persist()
            case .fileIssue(let title, let body, let runID):
                try await fileIssue(
                    title: title,
                    body: body,
                    sourceRunID: runID,
                    in: repository
                )
            }
        } catch {
            logger.error("Action failed: \(error.localizedDescription)")
        }
    }

    /// Files a Backlog issue for a failed workflow run, with the log tail.
    private func fileIssue(
        title: String,
        body: String,
        sourceRunID: Int,
        in repository: Repository
    ) async throws(GitHubError) {
        var text = body
        if let run = workflowRun(sourceRunID, in: repository) {
            do {
                let log = try await actions.log(of: run)
                text += "\n\n```\n" + Self.tail(log, lines: 60) + "\n```"
            } catch {
                logger.error("Log failed: \(error.localizedDescription)")
            }
        }
        let created = try await github.createIssue(
            title: title,
            body: text,
            in: repository
        )
        workspace.issues[repository.id, default: []].append(created)
        await execute(
            .setStatus(issue: created.number, .backlog),
            in: repository
        )
    }

    private static func tail(_ text: String, lines count: Int) -> String {
        text.split(separator: "\n", omittingEmptySubsequences: false)
            .suffix(count).joined(separator: "\n")
    }

    private func workflowRun(
        _ id: Int,
        in repository: Repository
    ) -> WorkflowRun? {
        workspace.workflowRuns[repository.id]?.first { $0.id == id }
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

    private func dispatch(
        _ role: AgentRole,
        pullRequest number: Int,
        in repository: Repository
    ) async throws(ActionsError) {
        guard let pr = pullRequest(number, in: repository) else { return }
        let file = role == .build ? "pm-build.yml" : "pm-test.yml"
        try await actions.dispatch(
            workflowPath: ".github/workflows/" + file,
            ref: pr.headBranch,
            inputs: ["pr": String(number)],
            in: repository
        )
        if let issueNumber = pr.issueNumber {
            record(
                repository.id,
                issueNumber,
                role,
                String(
                    localized: "Pipeline.History.Dispatched",
                    defaultValue: "Started the \(role.name) workflow"
                )
            )
        }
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
    /// Picks up runs that were active when the app quit.
    public func resumeInterrupted() async {
        let loaded: [AgentRun]
        do {
            loaded = try await runStore.load()
        } catch {
            logger.error("Load runs failed: \(error.localizedDescription)")
            return
        }
        let known = Set(loaded.map(\.id))
        workspace.runs = loaded + workspace.runs.filter {
            !known.contains($0.id)
        }
        for run in loaded where run.state.isActive {
            await resume(run)
        }
    }

    private func resume(_ run: AgentRun) async {
        guard
            let repository = workspace.repositories.first(
                where: { $0.id == run.repositoryID }
            ),
            let path = run.worktreePath
        else {
            await markFailed(run.id, "The run could not be resumed.")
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
            launch(request, task: nil, repository: repository)
        } catch {
            logger.error("Resume failed: \(error.localizedDescription)")
            await markFailed(run.id, error.localizedDescription)
        }
    }

    private func gitDirectory(for repository: Repository) -> URL? {
        workspace.settings(for: repository.id).localPath.map {
            URL(filePath: $0).appending(path: ".git")
        }
    }

    private func timeLimit(for repository: Repository) -> Duration {
        .seconds(workspace.settings(for: repository.id).timeLimitMinutes * 60)
    }

    private func startRun(
        _ repository: Repository,
        _ role: AgentRole,
        issue number: Int,
        task: AgentTask
    ) async {
        guard let issue = issue(number, in: repository) else { return }
        let settings = workspace.settings(for: repository.id)
        // One gate for every start; no await until the run is appended.
        guard !workspace.isPaused, !settings.isPaused else {
            logger.info("Paused, not starting \(role.name) for #\(number)")
            return
        }
        let key = "\(repository.id)#\(number)"
        let hasActiveRun = workspace.runs.contains {
            $0.repositoryID == repository.id && $0.issueNumber == number
                && $0.state.isActive
        }
        guard !hasActiveRun, inFlight.insert(key).inserted else { return }
        defer { inFlight.remove(key) }
        let attempts = workspace.runs.filter {
            $0.repositoryID == repository.id
                && $0.issueNumber == number && $0.role == role
        }.count
        if role == .code && attempts >= settings.attemptLimit {
            guard !issue.isBlocked else { return }
            await ask(
                issue,
                id: number,
                role: .code,
                prompt: PipelineText.attemptLimit(issue: number),
                in: repository
            )
            return
        }
        let runID = UUID()
        let branch = "pm/issue-\(number)"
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
            summary: ""
        )
        guard let localPath = settings.localPath else {
            logger.info("No local folder for \(repository.id)")
            return
        }
        do {
            let worktree = try await worktrees.prepare(
                repository,
                clone: URL(filePath: localPath),
                issue: number,
                branch: branch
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
                    context: text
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
            launch(request, task: task, repository: repository)
            if case .fixFailure(let id) = task {
                await postFailureComment(
                    workflowRunID: id,
                    log: text ?? "",
                    agentRunID: runID,
                    issue: number,
                    in: repository
                )
            }
        } catch {
            logger.error("Start failed: \(error.localizedDescription)")
            run.state = .failed
            run.endedAt = now()
            run.summary = error.localizedDescription
            workspace.runs.append(run)
            await saveRuns()
            if role == .code { await resetStatus(of: number, in: repository) }
        }
    }

    /// Tells the pull request why Code is working again. Never blocks.
    private func postFailureComment(
        workflowRunID: Int,
        log: String,
        agentRunID: UUID,
        issue number: Int,
        in repository: Repository
    ) async {
        guard let failed = workflowRun(workflowRunID, in: repository) else {
            return
        }
        let target = failed.pullRequestNumber
            ?? workspace.pullRequests[repository.id]?.first {
                $0.issueNumber == number && $0.state == .open
            }?.number
        guard let target else { return }
        let role = failed.role ?? .build
        let body = AgentMarker(role: role, runID: agentRunID).stamp(
            PipelineText.fixFailureComment(
                role: role.name,
                url: failed.url,
                log: Self.tail(log, lines: 40)
            )
        )
        do {
            _ = try await github.postComment(body, on: target, in: repository)
        } catch {
            logger.error("Comment failed: \(error.localizedDescription)")
        }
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
        await execute(.setStatus(issue: number, .todo), in: repository)
    }

    /// Untrusted text the prompt quotes: a comment or a workflow log.
    private func context(
        for task: AgentTask,
        in repository: Repository,
        _ issue: Issue
    ) async -> String? {
        switch task {
        case .triageComment(let id), .answerComment(let id):
            return workspace.comments[repository.id]?[issue.number]?
                .first { $0.id == id }?.body
        case .fixFailure(let id):
            guard
                let run = workspace.workflowRuns[repository.id]?
                    .first(where: { $0.id == id })
            else { return nil }
            do {
                return String(try await actions.log(of: run).suffix(12_000))
            } catch {
                logger.error("Log failed: \(error.localizedDescription)")
                return nil
            }
        case .prFeedback(let number, let ids):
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
        case .triageNew, .code:
            return nil
        }
    }

    private func launch(
        _ request: AgentRunRequest,
        task: AgentTask?,
        repository: Repository
    ) {
        let id = request.run.id
        tasks[id] = Task { [self] in
            await consume(request, task: task, repository: repository)
            tasks[id] = nil
        }
    }

    private func consume(
        _ request: AgentRunRequest,
        task: AgentTask?,
        repository: Repository
    ) async {
        var outcome: AgentOutcome?
        for await event in await runner.start(request) {
            switch event {
            case .started:
                break
            case .log(let entry):
                workspace.logs[request.run.sessionID, default: []]
                    .append(entry)
            case .finished(let result):
                outcome = result
            }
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
        else { return }
        var run = workspace.runs[index]
        // A tick in between must not take the follow-up's place.
        deciding.insert(repository.id)
        defer { deciding.remove(repository.id) }
        let stoppedByUser = run.state == .stopped
        if run.state != .stopped {
            switch outcome {
            case .none:
                run.state = .failed
            case .some(let result) where result.timedOut:
                run.state = .stopped
            case .some(let result):
                run.state = result.exitCode == 0 ? .succeeded : .failed
            }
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
        switch task {
        case .triageComment(let commentID):
            await applyDecision(
                text,
                commentID: commentID,
                issue: number,
                in: repository
            )
        case .prFeedback(let number, let ids):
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
        for id in replies.keys.sorted() {
            guard
                let reply = replies[id], !reply.isEmpty,
                commentIDs.contains(id),
                feedback.contains(where: { $0.id == id && $0.path != nil })
            else { continue }
            do {
                try await github.replyToReviewComment(
                    AgentMarker(role: .code, runID: run.id).stamp(reply),
                    commentID: id,
                    pullRequest: number,
                    in: repository
                )
            } catch {
                logger.error(
                    "Reply failed: \(error.localizedDescription)"
                )
            }
        }
    }

    /// Acts on the `PM-DECISION:` line that ends a Triage comment run.
    private func applyDecision(
        _ text: String,
        commentID: Int,
        issue number: Int,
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
        let pr = workspace.pullRequests[repository.id]?.first {
            $0.issueNumber == number && $0.state == .open
        }
        switch decision {
        case "answer":
            await startRun(
                repository,
                .comment,
                issue: number,
                task: .answerComment(commentID: commentID)
            )
        case "code":
            if let pr, !pr.isDraft {
                await execute(
                    .convertToDraft(pullRequest: pr.number),
                    in: repository
                )
            }
            await startRun(
                repository,
                .code,
                issue: number,
                task: .code(brief: brief)
            )
        case "build", "test":
            guard let pr else { return }
            guard
                WorkflowApproval.isDispatchAllowed(
                    pr,
                    settings: workspace.settings(for: repository.id)
                )
            else {
                await askForApproval(pr, in: repository)
                return
            }
            await execute(
                .dispatchWorkflow(
                    decision == "build" ? .build : .test,
                    pullRequest: pr.number
                ),
                in: repository
            )
        default:
            logger.error("Triage gave no usable decision")
        }
    }

    /// Mirrors the engine's approval question for a pull request.
    private func askForApproval(
        _ pr: PullRequest,
        in repository: Repository
    ) async {
        guard
            let number = pr.issueNumber,
            let issue = issue(number, in: repository),
            !issue.isBlocked
        else { return }
        await ask(
            issue,
            id: pr.number,
            role: .build,
            prompt: PipelineText.approval(pullRequest: pr.number),
            kind: .approval(prNumber: pr.number, sha: pr.headSHA),
            options: PipelineText.approvalOptions,
            in: repository
        )
    }

    private func ask(
        _ issue: Issue,
        id: Int,
        role: AgentRole,
        prompt: String,
        kind: QuestionKind = .answer,
        options: [String] = [],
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
                    options: options,
                    kind: kind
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
            guard !unpushed else { return }
            try await worktrees.remove(at: url, discardingWork: false)
        } catch {
            logger.error(
                "Worktree cleanup failed: \(error.localizedDescription)"
            )
        }
    }

    private func stop(_ id: UUID) async {
        await runner.stop(runID: id)
        guard let index = workspace.runs.firstIndex(where: { $0.id == id })
        else { return }
        workspace.runs[index].state = .stopped
        workspace.runs[index].endedAt = now()
        await saveRuns()
    }

    private func markFailed(_ id: UUID, _ text: String) async {
        guard let index = workspace.runs.firstIndex(where: { $0.id == id })
        else { return }
        workspace.runs[index].state = .failed
        workspace.runs[index].endedAt = now()
        workspace.runs[index].summary = text
        await saveRuns()
    }

    private func saveRuns() async {
        do {
            try await runStore.save(workspace.runs)
        } catch {
            logger.error("Save runs failed: \(error.localizedDescription)")
        }
    }
}
