import Foundation
import Testing
@testable import ProjectManager

@MainActor
struct AgentsViewModelTests {
    private let repository = DemoData.fieldnote

    private func makeViewModel(
        workspace: Workspace,
        worktrees: MockWorktreeService = MockWorktreeService(),
        logStore: MockLogStore = MockLogStore(),
        runner: MockAgentRunner = MockAgentRunner()
    ) -> DefaultAgentsViewModel {
        DefaultAgentsViewModel(
            workspace: workspace,
            repository: DemoData.fieldnote,
            runner: runner,
            worktrees: worktrees,
            logStore: logStore,
            paths: AppPaths(root: URL(filePath: "/tmp/pm-test")),
            now: { DemoData.now }
        )
    }

    @Test func groupsRunsIntoSections() {
        let viewModel = makeViewModel(workspace: DemoData.workspace())
        let sections = viewModel.sections
        #expect(sections.map(\.id) == [
            "running", "queued", "needsInput", "recent"
        ])
        #expect(sections[0].rows.count == 2)
        #expect(sections[1].rows.count == 1)
        #expect(sections[2].rows.count == 1)
        #expect(sections[3].rows.count == 8)
        #expect(sections[0].title == "Running")
    }

    @Test func emptyWorkspaceHasNoSections() {
        let viewModel = makeViewModel(workspace: Workspace())
        #expect(viewModel.sections.isEmpty)
    }

    @Test func otherRepositoriesAreHidden() {
        let workspace = DemoData.workspace()
        workspace.runs = workspace.runs.map {
            AgentRun(
                id: $0.id,
                repositoryID: "someone/else",
                issueNumber: $0.issueNumber,
                role: $0.role,
                model: $0.model,
                state: $0.state,
                sessionID: $0.sessionID,
                attempt: $0.attempt,
                startedAt: $0.startedAt,
                summary: $0.summary
            )
        }
        #expect(makeViewModel(workspace: workspace).sections.isEmpty)
    }

    @Test func rowTextCombinesRoleIssueAndModel() throws {
        let viewModel = makeViewModel(workspace: DemoData.workspace())
        let running = try #require(
            viewModel.sections.first?.rows.first { $0.id == DemoData.uuid(9) }
        )
        #expect(running.title == "Test · #138")
        #expect(running.detail == "Sonnet (latest) · worktree 138")
        let recent = try #require(viewModel.sections.last?.rows.first)
        #expect(recent.detail.hasSuffix("cleaned up"))
    }

    @Test func elapsedFormatsMinutesAndSeconds() {
        let start = Date(timeIntervalSince1970: 0)
        #expect(AgentRowModel.duration(from: start, to: start + 124) == "2:04")
        #expect(AgentRowModel.duration(from: start, to: start - 5) == "0:00")
    }

    @Test func stopTerminatesAndMarksTheRunStopped() async {
        let workspace = DemoData.workspace()
        let runner = MockAgentRunner()
        let viewModel = makeViewModel(workspace: workspace, runner: runner)
        viewModel.selectedRunID = DemoData.uuid(9)
        #expect(viewModel.canStop)
        await viewModel.stop()
        let run = workspace.runs.first { $0.id == DemoData.uuid(9) }
        #expect(run?.state == .stopped)
        #expect(run?.stopReason == .user)
        #expect(run?.endedAt == DemoData.now)
        #expect(await runner.calls == ["stop \(DemoData.uuid(9))"])
        #expect(!viewModel.canStop)
    }

    @Test func cannotStopAFinishedRun() {
        let viewModel = makeViewModel(workspace: DemoData.workspace())
        viewModel.selectedRunID = DemoData.uuid(1)
        #expect(!viewModel.canStop)
    }

    @Test func loadLogShowsTheSessionLog() async {
        let workspace = Workspace(runs: DemoData.runs())
        let sessionID = DemoData.uuid(109)
        let entries = [
            LogEntry(id: 0, date: nil, kind: .assistant, text: "Watching"),
            LogEntry(id: 1, date: nil, kind: .error, text: "Broke")
        ]
        let viewModel = makeViewModel(
            workspace: workspace,
            logStore: MockLogStore(logs: [sessionID: entries])
        )
        viewModel.selectedRunID = DemoData.uuid(9)
        await viewModel.loadLog()
        #expect(viewModel.logLines.map(\.text) == ["Watching", "Broke"])
        #expect(viewModel.logLines.map(\.kind) == [.assistant, .error])
    }

    @Test func discardFlowRemovesTheWorktree() async {
        let workspace = DemoData.workspace()
        let path = "/tmp/pm-test/worktrees/northwind-labs/Fieldnote/142"
        let url = URL(filePath: path)
        guard let index = workspace.runs.firstIndex(
            where: { $0.id == DemoData.uuid(5) }
        ) else {
            Testing.Issue.record("Missing demo run")
            return
        }
        workspace.runs[index].state = .failed
        workspace.runs[index].worktreePath = path
        let worktrees = MockWorktreeService(existing: [url], unpushed: [url])
        let viewModel = makeViewModel(
            workspace: workspace,
            worktrees: worktrees
        )
        viewModel.selectedRunID = DemoData.uuid(5)
        #expect(!viewModel.canDiscard)
        await viewModel.loadLog()
        #expect(viewModel.canDiscard)

        viewModel.requestDiscard()
        #expect(viewModel.isDiscardConfirmationShown)
        await viewModel.discard()
        #expect(!viewModel.isDiscardConfirmationShown)
        #expect(workspace.runs[index].worktreePath == nil)
        #expect(!viewModel.canDiscard)
        #expect(await worktrees.existing.isEmpty)
        #expect(viewModel.errorMessage == nil)
    }

    @Test func discardFailureShowsAnError() async {
        let workspace = DemoData.workspace()
        let path = "/tmp/pm-test/worktrees/northwind-labs/Fieldnote/142"
        guard let index = workspace.runs.firstIndex(
            where: { $0.id == DemoData.uuid(5) }
        ) else {
            Testing.Issue.record("Missing demo run")
            return
        }
        workspace.runs[index].state = .stopped
        workspace.runs[index].worktreePath = path
        let worktrees = MockWorktreeService(
            existing: [URL(filePath: path)],
            unpushed: [URL(filePath: path)]
        )
        let viewModel = makeViewModel(
            workspace: workspace,
            worktrees: worktrees
        )
        viewModel.selectedRunID = DemoData.uuid(5)
        await worktrees.setError(.gitFailed("locked"))
        await viewModel.discard()
        #expect(viewModel.errorMessage != nil)
        #expect(viewModel.isErrorShown)
        #expect(workspace.runs[index].worktreePath == path)
        viewModel.isErrorShown = false
        #expect(viewModel.errorMessage == nil)
    }

    @Test func requestDiscardDoesNothingWithoutUnpushedWork() {
        let viewModel = makeViewModel(workspace: DemoData.workspace())
        viewModel.selectedRunID = DemoData.uuid(1)
        viewModel.requestDiscard()
        #expect(!viewModel.isDiscardConfirmationShown)
    }
}
