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

@MainActor
struct PipelineDriverGateTests {
    private typealias F = PipelineFixtures

    private struct Rig {
        let driver: PipelineDriver
        let workspace: Workspace
        let actions: MockActionsService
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
        let actions = MockActionsService()
        let runner = ScriptedRunner(outcome: outcome) {
            onStart?(workspace)
        }
        let root = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        let driver = PipelineDriver(
            workspace: workspace,
            github: github,
            actions: actions,
            runner: runner,
            worktrees: MockWorktreeService(),
            runStore: MockRunStore(),
            paths: AppPaths(root: root),
            writeSettings: { $0.appending(path: "settings.json") },
            engine: engine
        )
        return Rig(driver: driver, workspace: workspace, actions: actions)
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
                .startAgent(.code, issue: 1, task: .code(brief: nil))
            ]
        )
    }

    private func run(_ rig: Rig) async {
        await rig.driver.tick(F.repository)
        await rig.driver.waitForRuns()
    }

    private var workflowPR: PullRequest {
        F.pullRequest(5, files: [".github/workflows/x.yml"])
    }

    // MARK: Approval gate

    @Test func buildDecisionNeedingApprovalAsksAndDoesNotDispatch() async {
        let rig = rig(
            pullRequests: [workflowPR],
            outcome: Self.outcome("PM-DECISION: build"),
            engine: triage()
        )
        await run(rig)
        let calls = await rig.actions.calls
        #expect(!calls.contains { $0.contains("pm-build.yml") })
        #expect(
            rig.workspace.questions.map(\.kind)
                == [.approval(prNumber: 5, sha: "sha1")]
        )
        let issue = rig.workspace.issues[F.repository.id]?.first
        #expect(issue?.isBlocked == true)
    }

    @Test func approvedWorkflowChangeIsDispatched() async {
        let rig = rig(
            pullRequests: [workflowPR],
            settings: [
                RepositorySettings(
                    repositoryID: F.repository.id,
                    approvedChanges: ["5@sha1"]
                )
            ],
            outcome: Self.outcome("PM-DECISION: test"),
            engine: triage()
        )
        await run(rig)
        let calls = await rig.actions.calls
        #expect(calls.contains { $0.contains("pm-test.yml") })
        #expect(rig.workspace.questions.isEmpty)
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
            issues: [F.issue(1, status: .inProgress, labels: ["ready"])],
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
            status: .inProgress,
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
            issues: [F.issue(1, status: .inProgress, labels: ["ready"])],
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
        #expect(rig.workspace.questions.count == 1)
        let issue = rig.workspace.issues[F.repository.id]?.first
        #expect(issue?.isBlocked == true)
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
            onStart: { $0.runs[$0.runs.count - 1].state = .stopped },
            engine: code()
        )
        await run(rig)
        let issue = rig.workspace.issues[F.repository.id]?.first
        #expect(issue?.isBlocked == true)
        #expect(issue?.status == .inProgress)
    }
}
