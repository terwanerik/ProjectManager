import Foundation
import Testing
@testable import ProjectManager

@MainActor
struct BoardViewModelRunTests {
    private let repo = Repository(
        id: "o/r",
        owner: "o",
        name: "r",
        isPrivate: false,
        defaultBranch: "main"
    )

    private final class Wakes {
        var ids: [String] = []
    }

    private func make(
        status: IssueStatus = .todo,
        runs: [AgentRun] = [],
        isPaused: Bool = false
    ) -> (DefaultBoardViewModel, Workspace, Wakes) {
        let issue = ProjectManager.Issue(
            number: 1,
            nodeID: "n1",
            repositoryID: repo.id,
            title: "Title",
            body: "",
            author: "me",
            status: status,
            labels: [],
            assignees: [],
            updatedAt: Date(timeIntervalSince1970: 1_000_000)
        )
        let workspace = Workspace(
            account: "me",
            repositories: [repo],
            issues: [repo.id: [issue]],
            runs: runs,
            isPaused: isPaused
        )
        let wakes = Wakes()
        let viewModel = DefaultBoardViewModel(
            workspace: workspace,
            repository: repo,
            github: MockGitHubService(issues: [repo.id: [issue]]),
            settingsStore: MockSettingsStore(),
            sync: MockIssueSyncService(),
            runner: MockAgentRunner(),
            wake: { wakes.ids.append($0) }
        )
        return (viewModel, workspace, wakes)
    }

    @Test func runQueuesOnceAndWakes() {
        let (viewModel, workspace, wakes) = make()
        viewModel.run(.triage, on: 1)
        viewModel.run(.triage, on: 1)
        #expect(workspace.manualStarts.count == 1)
        #expect(wakes.ids == [repo.id, repo.id])
        viewModel.run(.code, on: 1)
        #expect(workspace.manualStarts.count == 2)
    }

    @Test func runWhilePausedSetsTheErrorAndQueuesNothing() {
        let (viewModel, workspace, wakes) = make(isPaused: true)
        viewModel.run(.code, on: 1)
        #expect(viewModel.errorMessage == viewModel.text.pausedRun)
        #expect(workspace.manualStarts.isEmpty)
        #expect(wakes.ids.isEmpty)
    }

    @Test func canRunIsFalseWithAnActiveRunOrAClosedIssue() {
        let active = AgentRun(
            id: UUID(),
            repositoryID: repo.id,
            issueNumber: 1,
            role: .code,
            model: .sonnet,
            state: .running,
            sessionID: UUID(),
            attempt: 1,
            startedAt: Date(timeIntervalSince1970: 1_000_000),
            summary: ""
        )
        #expect(make().0.canRun(on: 1))
        #expect(!make(runs: [active]).0.canRun(on: 1))
        #expect(!make(status: .done).0.canRun(on: 1))
    }
}
