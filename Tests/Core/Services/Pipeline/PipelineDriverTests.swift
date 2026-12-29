import Foundation
import Testing
@testable import ProjectManager

@MainActor
struct PipelineDriverTests {
    private typealias F = PipelineFixtures

    private struct Rig {
        let driver: PipelineDriver
        let workspace: Workspace
        let runner: MockAgentRunner
        let worktrees: MockWorktreeService
        let runStore: MockRunStore
        let github: MockGitHubService
    }

    private func rig(
        issues: [ProjectManager.Issue] = [F.issue(1)],
        comments: [Int: [ProjectManager.Comment]] = [:],
        unpushed: Set<URL> = [],
        engine: (any PipelineEngine)? = nil
    ) -> Rig {
        let workspace = Workspace(
            repositories: [F.repository],
            issues: [F.repository.id: issues],
            comments: [F.repository.id: comments],
            settings: AppSettings(
                repositories: F.settingsWithFolder([])
            ),
            syncedRepositories: [F.repository.id]
        )
        let runner = MockAgentRunner()
        let worktrees = MockWorktreeService(unpushed: unpushed)
        let runStore = MockRunStore()
        let github = MockGitHubService(
            issues: [F.repository.id: issues],
            collaborators: [F.repository.id: ["me"]]
        )
        let root = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        let driver = PipelineDriver(
            workspace: workspace,
            github: github,
            runner: runner,
            worktrees: worktrees,
            runStore: runStore,
            paths: AppPaths(root: root),
            writeSettings: { $0.appending(path: "settings.json") },
            engine: engine ?? DefaultPipelineEngine()
        )
        return Rig(
            driver: driver,
            workspace: workspace,
            runner: runner,
            worktrees: worktrees,
            runStore: runStore,
            github: github
        )
    }

    private var worktreeURL: URL {
        URL(filePath: "/tmp/pm-worktrees").appending(path: "r/1")
    }

    @Test func startAgentWritesARunAndCallsTheRunner() async {
        let rig = rig()
        await rig.driver.tick(F.repository)
        await rig.driver.waitForRuns()
        #expect(rig.workspace.runs.count == 1)
        let run = rig.workspace.runs[0]
        #expect(run.role == AgentRole.triage)
        #expect(run.state == RunState.succeeded)
        #expect(run.summary == "Done.")
        #expect(await rig.runner.calls == ["start \(run.id)"])
        #expect(await rig.runStore.runs.count == 1)
        #expect(rig.workspace.history[F.repository.id]?[1]?.isEmpty == false)
    }

    @Test func startedRunCarriesTheEffortFromTheSettings() async {
        let rig = rig()
        rig.workspace.settings.repositories[0].efforts = [.triage: .high]
        await rig.driver.tick(F.repository)
        await rig.driver.waitForRuns()
        #expect(rig.workspace.runs.first?.effort == .high)
    }

    @Test func startedEventUpdatesTheRunSessionID() async {
        let rig = rig()
        let sessionID = UUID()
        let entry = LogEntry(id: 0, date: nil, kind: .assistant, text: "Hi")
        await rig.runner.setEvents([
            .started(sessionID: sessionID),
            .log(entry),
            .finished(
                AgentOutcome(
                    exitCode: 0,
                    resultText: "Done.",
                    costUSD: nil,
                    timedOut: false
                )
            )
        ])
        await rig.driver.tick(F.repository)
        await rig.driver.waitForRuns()
        #expect(rig.workspace.runs.first?.sessionID == sessionID)
        #expect(rig.workspace.logs[sessionID] == [entry])
    }

    @Test func finishedRunReportsItsRepository() async {
        let rig = rig()
        var finished: [String] = []
        rig.driver.onRunFinished = { finished.append($0) }
        await rig.driver.tick(F.repository)
        await rig.driver.waitForRuns()
        #expect(finished == [F.repository.id])
    }

    @Test func finishedRunRemovesItsCleanWorktree() async {
        let rig = rig()
        await rig.driver.tick(F.repository)
        await rig.driver.waitForRuns()
        #expect(await rig.worktrees.existing.isEmpty)
    }

    @Test func worktreeWithUnpushedWorkIsKept() async {
        let rig = rig(unpushed: [worktreeURL])
        await rig.driver.tick(F.repository)
        await rig.driver.waitForRuns()
        let calls = await rig.worktrees.calls
        #expect(calls.contains { $0.hasPrefix("hasUnpushedWork") })
        #expect(!calls.contains { $0.hasPrefix("remove") })
        #expect(await rig.worktrees.existing == [worktreeURL])
    }

    @Test func commentActionPostsAStampedCommentAndRecordsHistory() async {
        let rig = rig(
            engine: MockPipelineEngine(
                actions: [.comment(issue: 1, role: .code, text: "Which one?")]
            )
        )
        await rig.driver.tick(F.repository)
        let posted = rig.workspace.comments[F.repository.id]?[1] ?? []
        #expect(posted.count == 1)
        #expect(posted.first?.marker?.role == .code)
        #expect(posted.first?.body.contains("Which one?") == true)
        let history = rig.workspace.history[F.repository.id]?[1] ?? []
        #expect(history.map(\.text) == ["Commented: blocked"])
        let calls = await rig.github.calls
        #expect(calls.filter { $0.hasPrefix("postComment") }.count == 1)
    }

    @Test func failedCommentActionRecordsNothing() async {
        let rig = rig(
            engine: MockPipelineEngine(
                actions: [.comment(issue: 1, role: .code, text: "Which one?")]
            )
        )
        await rig.github.setPostCommentError(.offline)
        await rig.driver.tick(F.repository)
        #expect(rig.workspace.comments[F.repository.id]?[1] == nil)
        #expect(rig.workspace.history[F.repository.id]?[1] == nil)
    }

    @Test func labelActionsReachGitHubAndTheWorkspace() async {
        let rig = rig(
            engine: MockPipelineEngine(
                actions: [
                    .addLabel(issue: 1, "ready"),
                    .setStatus(issue: 1, .todo)
                ]
            )
        )
        await rig.driver.tick(F.repository)
        let issue = rig.workspace.issues[F.repository.id]?.first
        let labels: [String]? = issue?.labels
        #expect(labels == ["ready"])
        #expect(issue?.status == IssueStatus.todo)
        let githubCalls = await rig.github.calls
        #expect(githubCalls.count == 3)
    }

    @Test func oldCommentsAreNotWorkOnFirstLaunch() async {
        let issue = F.issue(
            1,
            status: .inReview,
            labels: ["ready"]
        )
        let rig = rig(
            issues: [issue],
            comments: [1: [F.comment(10)]]
        )
        await rig.driver.tick(F.repository)
        await rig.driver.waitForRuns()
        #expect(rig.workspace.runs.isEmpty)
    }

    @Test func nobodyStartsWhenCollaboratorsAreUnknown() async {
        let rig = rig()
        await rig.github.setError(.offline)
        await rig.driver.tick(F.repository)
        #expect(rig.workspace.runs.isEmpty)
    }

    @Test func resumeRestartsActiveRuns() async {
        let rig = rig()
        var run = F.run(.code, .running)
        run.worktreePath = "/tmp/pm-worktrees/r/1"
        await rig.runStore.setRuns([run])
        await rig.driver.resumeInterrupted()
        await rig.driver.waitForRuns()
        #expect(rig.workspace.runs.first?.state == RunState.succeeded)
        #expect(await rig.runner.calls == ["start \(run.id)"])
    }

    @Test func unresumableCodeRunPutsTheIssueBackToTodo() async {
        let rig = rig(issues: [F.issue(1, status: .inProgress)])
        await rig.runStore.setRuns([F.run(.code, .running)])
        await rig.driver.resumeInterrupted()
        #expect(rig.workspace.runs.first?.state == RunState.failed)
        let issue = rig.workspace.issues[F.repository.id]?.first
        #expect(issue?.status == IssueStatus.todo)
        #expect(await rig.github.calls.isEmpty == false)
    }
}
