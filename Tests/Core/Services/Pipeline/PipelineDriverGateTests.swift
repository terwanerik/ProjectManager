import Foundation
import Testing
@testable import ProjectManager

/// Stands in for the agent process; `onStart` can change the workspace.
private actor ScriptedRunner: AgentRunner {
    let outcome: AgentOutcome
    let onStart: @MainActor @Sendable () -> Void

    init(
        outcome: AgentOutcome,
        onStart: @escaping @MainActor @Sendable () -> Void = {}
    ) {
        self.outcome = outcome
        self.onStart = onStart
    }

    func start(_ request: AgentRunRequest) async -> AsyncStream<AgentEvent> {
        await onStart()
        let outcome = outcome
        return AsyncStream { continuation in
            continuation.yield(.finished(outcome))
            continuation.finish()
        }
    }

    func stop(runID: UUID) async {}
}

/// Keeps every run going until it is stopped.
private actor HangingRunner: AgentRunner {
    private var running: [UUID: AsyncStream<AgentEvent>.Continuation] = [:]

    func start(_ request: AgentRunRequest) async -> AsyncStream<AgentEvent> {
        let (stream, continuation) = AsyncStream<AgentEvent>.makeStream()
        running[request.run.id] = continuation
        return stream
    }

    func stop(runID: UUID) async {
        running.removeValue(forKey: runID)?.finish()
    }
}

/// Starts one Code run, then stops whatever is active.
private struct StopActiveRunsEngine: PipelineEngine {
    nonisolated func actions(
        for snapshot: PipelineSnapshot
    ) -> [PipelineAction] {
        guard !snapshot.runs.isEmpty else {
            return [
                .startAgent(
                    .code,
                    issue: 1,
                    task: .code(brief: nil, commentID: nil)
                )
            ]
        }
        return snapshot.runs.filter(\.state.isActive).map { .stopRun($0.id) }
    }
}

@MainActor
struct PipelineDriverGateTests {
    private typealias F = PipelineFixtures

    private struct Rig {
        let driver: PipelineDriver
        let workspace: Workspace
        let root: URL
    }

    private static func outcome(
        _ text: String = "",
        exitCode: Int32 = 0,
        timedOut: Bool = false
    ) -> AgentOutcome {
        AgentOutcome(
            exitCode: exitCode,
            resultText: text,
            costUSD: nil,
            timedOut: timedOut
        )
    }

    private func rig(
        issues: [ProjectManager.Issue] = [F.issue(1, status: .inProgress)],
        comments: [Int: [ProjectManager.Comment]] = [:],
        pullRequests: [PullRequest] = [],
        runs: [AgentRun] = [],
        settings: [RepositorySettings] = [],
        outcome: AgentOutcome = PipelineDriverGateTests.outcome(),
        onStart: (@MainActor @Sendable (Workspace) -> Void)? = nil,
        runner: (any AgentRunner)? = nil,
        runStore: MockRunStore = MockRunStore(),
        worktrees: MockWorktreeService = MockWorktreeService(),
        now: Date = F.now,
        engine: any PipelineEngine
    ) -> Rig {
        let id = F.repository.id
        let workspace = Workspace(
            repositories: [F.repository],
            issues: [id: issues],
            pullRequests: [id: pullRequests],
            comments: [id: comments],
            runs: runs,
            settings: AppSettings(
                repositories: F.settingsWithFolder(settings)
            ),
            syncedRepositories: [id]
        )
        let github = MockGitHubService(
            issues: [id: issues],
            pullRequests: [id: pullRequests],
            collaborators: [id: ["me"], "o/s": ["me"]]
        )
        let scripted = ScriptedRunner(outcome: outcome) {
            onStart?(workspace)
        }
        let root = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        let driver = PipelineDriver(
            workspace: workspace,
            github: github,
            runner: runner ?? scripted,
            worktrees: worktrees,
            runStore: runStore,
            paths: AppPaths(root: root),
            writeSettings: { $0.appending(path: "settings.json") },
            engine: engine,
            now: { now }
        )
        return Rig(driver: driver, workspace: workspace, root: root)
    }

    private func triage(_ comment: Int = 10) -> MockPipelineEngine {
        MockPipelineEngine(
            actions: [
                .startAgent(
                    .triage,
                    issue: 1,
                    task: .triageComment(commentID: comment)
                )
            ]
        )
    }

    private func code(_ extra: [PipelineAction] = []) -> MockPipelineEngine {
        MockPipelineEngine(
            actions: extra + [
                .startAgent(
                    .code,
                    issue: 1,
                    task: .code(brief: nil, commentID: nil)
                )
            ]
        )
    }

    private func run(_ rig: Rig) async {
        await rig.driver.tick(F.repository)
        await rig.driver.waitForRuns()
    }

    // MARK: Seeding

    @Test func repositoryAddedLaterHasItsOldCommentsSeeded() async {
        let second = Repository(
            id: "o/s",
            owner: "o",
            name: "s",
            isPrivate: false,
            defaultBranch: "main"
        )
        let rig = rig(
            issues: [F.issue(1, status: .inReview, labels: ["ready"])],
            engine: DefaultPipelineEngine()
        )
        await run(rig)
        let issue = ProjectManager.Issue(
            number: 1,
            nodeID: "n1",
            repositoryID: second.id,
            title: "Title",
            body: "Body",
            author: "me",
            status: .inReview,
            labels: ["ready"],
            assignees: [],
            updatedAt: F.now
        )
        rig.workspace.repositories.append(second)
        rig.workspace.issues[second.id] = [issue]
        rig.workspace.comments[second.id] = [1: [F.comment(10)]]
        rig.workspace.syncedRepositories.insert(second.id)
        await rig.driver.tick(second)
        await rig.driver.waitForRuns()
        #expect(rig.workspace.runs.isEmpty)
    }

    @Test func unsyncedRepositoryIsNotTicked() async {
        let rig = rig(
            issues: [F.issue(1)],
            engine: MockPipelineEngine(
                actions: [
                    .startAgent(.triage, issue: 1, task: .triageNew)
                ]
            )
        )
        rig.workspace.syncedRepositories = []
        await run(rig)
        #expect(rig.workspace.runs.isEmpty)
    }

    @Test func repositoryWithoutLocalFolderIsNotTicked() async {
        let rig = rig(
            issues: [F.issue(1)],
            engine: MockPipelineEngine(
                actions: [
                    .startAgent(.triage, issue: 1, task: .triageNew)
                ]
            )
        )
        rig.workspace.settings.repositories = [
            .defaults(for: F.repository.id)
        ]
        await run(rig)
        #expect(rig.workspace.runs.isEmpty)
    }

    @Test func commentsArrivingAfterAnUnsyncedTickAreSeeded() async {
        let rig = rig(
            issues: [F.issue(1, status: .inReview, labels: ["ready"])],
            engine: DefaultPipelineEngine()
        )
        rig.workspace.syncedRepositories = []
        await run(rig)
        rig.workspace.comments[F.repository.id] = [1: [F.comment(10)]]
        rig.workspace.syncedRepositories.insert(F.repository.id)
        await run(rig)
        #expect(rig.workspace.runs.isEmpty)
    }

    // MARK: startRun gate

    @Test func pausedDriverStartsNoFollowUp() async {
        let rig = rig(
            outcome: Self.outcome("PM-DECISION: answer"),
            onStart: { $0.isPaused = true },
            engine: triage()
        )
        await run(rig)
        #expect(rig.workspace.runs.map(\.role) == [.triage])
    }

    @Test func attemptLimitIsRespectedForACodeDecision() async {
        let rig = rig(
            runs: [F.run(.code, .failed)],
            settings: [
                RepositorySettings(
                    repositoryID: F.repository.id,
                    attemptLimit: 1
                )
            ],
            outcome: Self.outcome("PM-DECISION: code"),
            engine: triage()
        )
        await run(rig)
        #expect(rig.workspace.runs.filter { $0.role == .code }.count == 1)
        #expect(agentComments(rig).count == 1)
        let issue = rig.workspace.issues[F.repository.id]?.first
        #expect(issue?.isBlocked == true)
        let history = rig.workspace.history[F.repository.id]?[1] ?? []
        let blockedEvents = history.filter { $0.text == "Commented: blocked" }
        #expect(blockedEvents.count == 1)
    }

    @Test func twoStartsForOneIssueGiveOneRun() async {
        let start = PipelineAction.startAgent(
            .triage,
            issue: 1,
            task: .triageNew
        )
        let rig = rig(engine: MockPipelineEngine(actions: [start, start]))
        await run(rig)
        #expect(rig.workspace.runs.count == 1)
    }

    // MARK: Code run endings

    @Test func failedCodeRunPutsTheIssueBackToTodo() async {
        let rig = rig(
            outcome: Self.outcome(exitCode: 1),
            engine: code()
        )
        await run(rig)
        let issue = rig.workspace.issues[F.repository.id]?.first
        #expect(issue?.status == .todo)
    }

    @Test func timedOutCodeRunPutsTheIssueBackToTodo() async {
        let rig = rig(
            outcome: Self.outcome(exitCode: 1, timedOut: true),
            engine: code()
        )
        await run(rig)
        let issue = rig.workspace.issues[F.repository.id]?.first
        #expect(issue?.status == .todo)
        #expect(issue?.isBlocked == false)
    }

    @Test func stoppedCodeRunIsBlockedAndKeepsItsStatus() async {
        let rig = rig(
            onStart: {
                $0.runs[$0.runs.count - 1].state = .stopped
                $0.runs[$0.runs.count - 1].stopReason = .user
            },
            engine: code()
        )
        await run(rig)
        let issue = rig.workspace.issues[F.repository.id]?.first
        #expect(issue?.isBlocked == true)
        #expect(issue?.status == .inProgress)
    }

    @Test func stoppedRunWithoutReasonIsNotBlocked() async {
        let rig = rig(
            onStart: { $0.runs[$0.runs.count - 1].state = .stopped },
            engine: code()
        )
        await run(rig)
        let issue = rig.workspace.issues[F.repository.id]?.first
        #expect(issue?.isBlocked == false)
        #expect(issue?.status == .todo)
    }

    @Test func engineStopOnCodeRunPutsTheIssueBackToTodo() async {
        let rig = rig(
            runner: HangingRunner(),
            engine: StopActiveRunsEngine()
        )
        await rig.driver.tick(F.repository)
        await rig.driver.tick(F.repository)
        await rig.driver.waitForRuns()
        let issue = rig.workspace.issues[F.repository.id]?.first
        #expect(issue?.status == .todo)
        #expect(issue?.isBlocked == false)
        #expect(rig.workspace.runs.map(\.state) == [.stopped])
        #expect(rig.workspace.runs.map(\.stopReason) == [.timeLimit])
    }

    // MARK: Resuming

    @Test func resumedRunGetsResumedAt() async {
        let runner = HangingRunner()
        var stored = F.run(.code, .running, age: 5 * 3600)
        stored.worktreePath = "/tmp/pm-worktrees/r/1"
        let store = MockRunStore(runs: [stored])
        let rig = rig(
            runner: runner,
            runStore: store,
            engine: DefaultPipelineEngine()
        )
        await rig.driver.resumeInterrupted()
        await rig.driver.tick(F.repository)
        #expect(rig.workspace.runs.first?.resumedAt == F.now)
        #expect(rig.workspace.runs.first?.state == .running)
        #expect(await store.runs.first?.resumedAt == F.now)
        await runner.stop(runID: stored.id)
        await rig.driver.waitForRuns()
    }

    // MARK: Comments and feedback that fail

    private static let reviewIssue = F.issue(
        1,
        status: .inReview,
        labels: ["ready"]
    )
    private static let later = F.now.addingTimeInterval(1000)

    /// Rig for the real engine; the first tick seeds the existing comments,
    /// so the comment under test arrives afterwards.
    private func engineRig(
        outcome: AgentOutcome = PipelineDriverGateTests.outcome(),
        onStart: (@MainActor @Sendable (Workspace) -> Void)? = nil,
        pullRequests: [PullRequest] = [],
        worktrees: MockWorktreeService = MockWorktreeService()
    ) -> Rig {
        rig(
            issues: [Self.reviewIssue],
            pullRequests: pullRequests,
            outcome: outcome,
            onStart: onStart,
            worktrees: worktrees,
            now: Self.later,
            engine: DefaultPipelineEngine()
        )
    }

    private func agentComments(_ rig: Rig) -> [ProjectManager.Comment] {
        (rig.workspace.comments[F.repository.id]?[1] ?? [])
            .filter(\.isFromAgent)
    }

    private func addComment(_ rig: Rig) async {
        await run(rig)
        rig.workspace.comments[F.repository.id] = [1: [F.comment(10)]]
    }

    private func addFeedback(_ rig: Rig) async {
        await run(rig)
        rig.workspace.pullRequests[F.repository.id] = [feedbackPullRequest]
    }

    private var feedbackPullRequest: PullRequest {
        F.pullRequest(
            5,
            isDraft: false,
            feedback: [F.comment(10, path: "A.swift")]
        )
    }

    private func roles(_ rig: Rig) -> [AgentRole] {
        rig.workspace.runs.map(\.role)
    }

    @Test func commentStaysPendingWhenPrepareFailsUntilTheLimit() async {
        let worktrees = MockWorktreeService()
        await worktrees.setError(.notFound)
        let rig = engineRig(worktrees: worktrees)
        await addComment(rig)
        await run(rig)
        #expect(rig.workspace.runs.map(\.state) == [.failed])
        await run(rig)
        await run(rig)
        #expect(rig.workspace.runs.count == 3)
        #expect(agentComments(rig).isEmpty)
        await run(rig)
        #expect(rig.workspace.runs.count == 3)
        #expect(agentComments(rig).count == 1)
        let issue = rig.workspace.issues[F.repository.id]?.first
        #expect(issue?.isBlocked == true)
    }

    @Test func failedPrepareIsTriagedOnTheNextTick() async {
        let worktrees = MockWorktreeService()
        await worktrees.setError(.notFound)
        let rig = engineRig(worktrees: worktrees)
        await addComment(rig)
        await run(rig)
        await worktrees.setError(nil)
        await run(rig)
        #expect(rig.workspace.runs.map(\.state) == [.failed, .succeeded])
    }

    @Test func startedCommentRunIsNotStartedAgain() async {
        let rig = engineRig()
        await addComment(rig)
        await run(rig)
        await run(rig)
        #expect(roles(rig) == [.triage])
    }

    @Test func startedFeedbackRunIsNotStartedAgain() async {
        let rig = engineRig()
        await addFeedback(rig)
        await run(rig)
        await run(rig)
        #expect(roles(rig) == [.code])
    }

    @Test func conflictingPullRequestReachesTheRunnerAsCode() async {
        let rig = engineRig(
            pullRequests: [
                F.pullRequest(5, isDraft: false, mergeable: .conflicting)
            ]
        )
        await run(rig)
        #expect(roles(rig) == [.code])
        #expect(
            rig.workspace.runs.first?.task
                == .fixConflicts(pullRequest: 5, baseBranch: "main")
        )
    }

    @Test(arguments: [false, true])
    func failedFeedbackRunsAreRetriedThenAsk(timedOut: Bool) async {
        let rig = engineRig(
            outcome: Self.outcome(exitCode: 1, timedOut: timedOut)
        )
        await addFeedback(rig)
        for _ in 0..<5 { await run(rig) }
        #expect(rig.workspace.runs.count == 3)
        #expect(agentComments(rig).count == 1)
    }

    @Test func stoppedCommentRunIsNotRetried() async {
        let rig = engineRig(onStart: {
            $0.runs[$0.runs.count - 1].state = .stopped
            $0.runs[$0.runs.count - 1].stopReason = .user
        })
        await addComment(rig)
        await run(rig)
        await run(rig)
        #expect(roles(rig) == [.triage])
    }

    @Test func stoppedFeedbackRunIsNotRetried() async {
        let rig = engineRig(onStart: {
            $0.runs[$0.runs.count - 1].state = .stopped
            $0.runs[$0.runs.count - 1].stopReason = .user
        })
        await addFeedback(rig)
        await run(rig)
        // Unblock it, so only the feedback itself could start a run.
        rig.workspace.issues[F.repository.id]?[0] = Self.reviewIssue
        await run(rig)
        #expect(roles(rig) == [.code])
    }

    @Test func pausedFollowUpSendsTheCommentToTriageAgain() async {
        let rig = engineRig(
            outcome: Self.outcome("PM-DECISION: answer"),
            onStart: { $0.isPaused = true }
        )
        await addComment(rig)
        await run(rig)
        #expect(roles(rig) == [.triage])
        rig.workspace.isPaused = false
        await run(rig)
        #expect(roles(rig) == [.triage, .triage])
    }

    // MARK: Resuming

    private func processedIDs(_ rig: Rig) async -> Set<Int>? {
        let load = await ProcessedCommentStore(
            url: rig.root.appending(path: "processed.json")
        ).load()
        guard case .loaded(let stored) = load else { return nil }
        return stored.comments
    }

    private func resumeRig(
        task: AgentTask,
        outcome: AgentOutcome,
        worktreePath: String? = "/tmp/pm-worktrees/r/1"
    ) async -> Rig {
        var stored = F.run(.triage, .running, task: task)
        stored.worktreePath = worktreePath
        let rig = rig(
            issues: [Self.reviewIssue],
            comments: [1: [F.comment(10)]],
            outcome: outcome,
            runStore: MockRunStore(runs: [stored]),
            engine: MockPipelineEngine()
        )
        await ProcessedCommentStore(
            url: rig.root.appending(path: "processed.json")
        ).save([10], seededRepositories: [F.repository.id])
        return rig
    }

    @Test func resumedTriageRunAppliesItsDecision() async {
        let rig = await resumeRig(
            task: .triageComment(commentID: 10),
            outcome: Self.outcome("PM-DECISION: answer")
        )
        await rig.driver.resumeInterrupted()
        await rig.driver.waitForRuns()
        #expect(roles(rig) == [.triage, .comment])
    }

    @Test func resumedRunThatFailsReleasesItsComment() async {
        let rig = await resumeRig(
            task: .triageComment(commentID: 10),
            outcome: Self.outcome(exitCode: 1)
        )
        await rig.driver.resumeInterrupted()
        await rig.driver.waitForRuns()
        #expect(await processedIDs(rig) == [])
    }

    @Test func runThatCannotBeResumedReleasesItsComment() async {
        let rig = await resumeRig(
            task: .triageComment(commentID: 10),
            outcome: Self.outcome(),
            worktreePath: nil
        )
        await rig.driver.resumeInterrupted()
        #expect(await processedIDs(rig) == [])
    }
}
