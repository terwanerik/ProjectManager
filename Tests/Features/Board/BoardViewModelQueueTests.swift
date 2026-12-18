import Foundation
import Testing
@testable import ProjectManager

@MainActor
struct BoardViewModelQueueTests {
    private let repo = Repository(
        id: "o/r",
        owner: "o",
        name: "r",
        isPrivate: false,
        defaultBranch: "main"
    )

    private func issue(
        _ number: Int,
        _ status: IssueStatus
    ) -> ProjectManager.Issue {
        ProjectManager.Issue(
            number: number,
            nodeID: "n\(number)",
            repositoryID: repo.id,
            title: "Title",
            body: "",
            author: "me",
            status: status,
            labels: [],
            assignees: [],
            updatedAt: Date(timeIntervalSince1970: 1_000_000 + Double(number))
        )
    }

    private func make(
        issues: [ProjectManager.Issue],
        runs: [AgentRun] = [],
        store: MockSettingsStore = MockSettingsStore(),
        runner: MockAgentRunner = MockAgentRunner()
    ) -> (DefaultBoardViewModel, Workspace, MockGitHubService) {
        let github = MockGitHubService(issues: [repo.id: issues])
        let workspace = Workspace(
            account: "me",
            repositories: [repo],
            issues: [repo.id: issues],
            runs: runs
        )
        let viewModel = DefaultBoardViewModel(
            workspace: workspace,
            repository: repo,
            github: github,
            settingsStore: store,
            sync: MockIssueSyncService(),
            runner: runner
        )
        return (viewModel, workspace, github)
    }

    private func todo(_ workspace: Workspace) -> [Int] {
        workspace.issues(in: repo.id, status: .todo).map(\.number)
    }

    private func run(_ issue: Int, _ state: RunState) -> AgentRun {
        AgentRun(
            id: UUID(),
            repositoryID: repo.id,
            issueNumber: issue,
            role: .code,
            model: .sonnet,
            state: state,
            sessionID: UUID(),
            attempt: 1,
            startedAt: Date(timeIntervalSince1970: 1_000_000),
            summary: ""
        )
    }

    private func eventually(_ condition: () async -> Bool) async -> Bool {
        for _ in 0..<200 {
            if await condition() { return true }
            do {
                try await Task.sleep(for: .milliseconds(10))
            } catch {
                return false
            }
        }
        return false
    }

    // MARK: Queue

    @Test func moveToTheTop() {
        let (viewModel, workspace, _) = make(issues: [
            issue(1, .todo), issue(2, .todo), issue(3, .todo)
        ])
        viewModel.moveInQueue(3, before: 1)
        #expect(todo(workspace) == [3, 1, 2])
    }

    @Test func moveToTheBottom() {
        let (viewModel, workspace, _) = make(issues: [
            issue(1, .todo), issue(2, .todo), issue(3, .todo)
        ])
        viewModel.moveInQueue(1, before: nil)
        #expect(todo(workspace) == [2, 3, 1])
    }

    @Test func moveBeforeACard() {
        let (viewModel, workspace, _) = make(issues: [
            issue(1, .todo), issue(2, .todo), issue(3, .todo)
        ])
        viewModel.moveInQueue(3, before: 2)
        #expect(todo(workspace) == [1, 3, 2])
    }

    @Test func staleNumbersArePruned() {
        let (viewModel, workspace, _) = make(issues: [
            issue(1, .todo), issue(2, .todo)
        ])
        workspace.settings.repositories = [
            RepositorySettings(repositoryID: repo.id, queueOrder: [9, 2, 8])
        ]
        viewModel.moveInQueue(1, before: nil)
        #expect(
            workspace.settings(for: repo.id).queueOrder == [2, 1]
        )
    }

    @Test func theSavedSettingsContainTheOrder() async {
        let store = MockSettingsStore()
        let (viewModel, _, _) = make(
            issues: [issue(1, .todo), issue(2, .todo)],
            store: store
        )
        viewModel.moveInQueue(2, before: 1)
        let saved = await eventually {
            await store.settings.settings(for: repo.id).queueOrder == [2, 1]
        }
        #expect(saved)
    }

    @Test func droppingABacklogIssueOnATodoCardMovesItThere() async {
        let (viewModel, workspace, _) = make(issues: [
            issue(1, .todo), issue(2, .todo), issue(3, .backlog)
        ])
        let accepted = viewModel.drop(
            [viewModel.dragItem(for: 3)],
            on: .todo,
            before: 2
        )
        #expect(accepted)
        let moved = await eventually { todo(workspace) == [1, 3, 2] }
        #expect(moved)
    }

    // MARK: Close

    @Test func closeAsNotPlannedSetsTheStatusAndCallsGitHub() async {
        let (viewModel, workspace, github) = make(issues: [issue(1, .todo)])
        await viewModel.close(1, reason: .notPlanned)
        #expect(
            workspace.issues[repo.id]?.first?.status == .notPlanned
        )
        #expect(
            await github.calls.contains("closeIssue o/r#1 notPlanned")
        )
        #expect(viewModel.errorMessage == nil)
    }

    @Test func aFailedCloseRollsBack() async {
        let (viewModel, workspace, github) = make(issues: [issue(1, .todo)])
        await github.setCloseError(.offline)
        await viewModel.close(1, reason: .completed)
        #expect(workspace.issues[repo.id]?.first?.status == .todo)
        #expect(viewModel.errorMessage != nil)
    }

    // MARK: Stop agent

    @Test func canStopAgentOnlyWithAnActiveRun() {
        let (viewModel, _, _) = make(
            issues: [issue(1, .inProgress), issue(2, .inProgress)],
            runs: [run(1, .running), run(2, .succeeded)]
        )
        #expect(viewModel.canStopAgent(on: 1))
        #expect(!viewModel.canStopAgent(on: 2))
        #expect(!viewModel.canStopAgent(on: 3))
    }

    @Test func stopAgentMarksTheRunAndStopsTheRunner() async {
        let runner = MockAgentRunner()
        let active = run(1, .running)
        let (viewModel, workspace, _) = make(
            issues: [issue(1, .inProgress)],
            runs: [active],
            runner: runner
        )
        await viewModel.stopAgent(on: 1)
        #expect(workspace.runs.first?.state == .stopped)
        #expect(workspace.runs.first?.stopReason == .user)
        #expect(await runner.calls == ["stop \(active.id)"])
        #expect(!viewModel.canStopAgent(on: 1))
    }
}
