import Foundation
import Testing
@testable import ProjectManager

@MainActor
struct AgentsViewModelStopTests {
    private func run(_ state: RunState) -> AgentRun {
        AgentRun(
            id: DemoData.uuid(200),
            repositoryID: DemoData.fieldnote.id,
            issueNumber: 1,
            role: .code,
            model: .sonnet,
            state: state,
            sessionID: UUID(),
            attempt: 1,
            startedAt: DemoData.now,
            summary: ""
        )
    }

    private func make(
        _ state: RunState,
        runner: MockAgentRunner = MockAgentRunner()
    ) -> (DefaultAgentsViewModel, Workspace) {
        let workspace = Workspace(runs: [run(state)])
        let viewModel = DefaultAgentsViewModel(
            workspace: workspace,
            repository: DemoData.fieldnote,
            runner: runner,
            worktrees: MockWorktreeService(),
            logStore: MockLogStore(),
            paths: AppPaths(root: URL(filePath: "/tmp/pm-test")),
            now: { DemoData.now }
        )
        return (viewModel, workspace)
    }

    @Test func aQueuedRunCanBeStopped() async {
        let runner = MockAgentRunner()
        let (viewModel, workspace) = make(.queued, runner: runner)
        viewModel.selectedRunID = DemoData.uuid(200)
        #expect(viewModel.canStop)
        await viewModel.stop()
        #expect(workspace.runs.first?.state == .stopped)
        #expect(workspace.runs.first?.stopReason == .user)
        #expect(await runner.calls == ["stop \(DemoData.uuid(200))"])
    }

    @Test func stopByIDLeavesFinishedRunsAlone() async {
        let runner = MockAgentRunner()
        let (viewModel, workspace) = make(.succeeded, runner: runner)
        await viewModel.stop(runID: DemoData.uuid(200))
        #expect(workspace.runs.first?.state == .succeeded)
        #expect(await runner.calls.isEmpty)
    }
}
