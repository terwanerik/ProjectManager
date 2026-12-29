import Foundation
import Testing
@testable import ProjectManager

@MainActor
struct ShellViewModelTests {
    private let repository = DemoData.fieldnote

    private func makeViewModel(
        workspace: Workspace? = nil,
        sync: MockIssueSyncService? = nil
    ) -> DefaultShellViewModel {
        let workspace = workspace ?? DemoData.workspace()
        return DefaultShellViewModel(
            workspace: workspace,
            repository: repository,
            board: DefaultBoardViewModel(
                workspace: workspace,
                repository: repository,
                github: MockGitHubService(),
                settingsStore: MockSettingsStore(),
                sync: sync ?? MockIssueSyncService(),
                runner: MockAgentRunner()
            )
        )
    }

    @Test func countsBlockedIssuesAndActiveRuns() {
        let workspace = DemoData.workspace()
        let viewModel = makeViewModel(workspace: workspace)
        let blocked = workspace.issuesNeedingYou(in: repository.id).count
        #expect(viewModel.badge(for: .board) == blocked)
        #expect(viewModel.needsAttention == (blocked > 0))
        #expect(
            viewModel.badge(for: .agents)
                == workspace.activeRuns(in: repository.id).count
        )
        #expect(viewModel.badge(for: .settings) == 0)
    }

    @Test func connectionText() {
        let workspace = Workspace(repositories: [repository])
        let viewModel = makeViewModel(workspace: workspace)
        #expect(viewModel.connectionText == nil)
        workspace.connection = .offline
        #expect(viewModel.connectionText != nil)
        workspace.connection = .rateLimited(until: DemoData.now)
        let text = viewModel.connectionText ?? ""
        #expect(text.contains(DemoData.now.formatted(
            date: .omitted,
            time: .shortened
        )))
    }

    @Test func shortcutsMapToSections() {
        let viewModel = makeViewModel()
        #expect(viewModel.section(forShortcut: 1) == .board)
        #expect(viewModel.section(forShortcut: 4) == .settings)
        #expect(viewModel.section(forShortcut: 0) == nil)
        #expect(viewModel.section(forShortcut: 5) == nil)
    }

    @Test func newIssueSelectsBoardAndPresents() {
        let viewModel = makeViewModel()
        viewModel.selection = .agents
        viewModel.newIssue()
        #expect(viewModel.selection == .board)
        #expect(viewModel.board.isNewIssuePresented)
    }

    @Test func toggleInspectorActsOnTheBoard() {
        let viewModel = makeViewModel()
        viewModel.toggleInspector()
        #expect(viewModel.board.isInspectorPresented)
        viewModel.commands.toggleInspector()
        #expect(!viewModel.board.isInspectorPresented)
    }

    @Test func refreshCommandSyncsTheBoard() async {
        let sync = MockIssueSyncService()
        let viewModel = makeViewModel(sync: sync)
        viewModel.commands.refresh()
        for _ in 0..<1000 where sync.refreshes.isEmpty {
            await Task.yield()
        }
        #expect(sync.refreshes.map(\.0) == [repository.id])
        #expect(sync.refreshes.map(\.1) == [true])
    }

    @Test func moveToTodoNeedsABacklogSelection() {
        let issue = ProjectManager.Issue(
            number: 7,
            nodeID: "n7",
            repositoryID: repository.id,
            title: "T",
            body: "",
            author: "me",
            status: .backlog,
            labels: [],
            assignees: [],
            updatedAt: DemoData.now
        )
        let workspace = Workspace(
            repositories: [repository],
            issues: [repository.id: [issue]]
        )
        let viewModel = makeViewModel(workspace: workspace)
        #expect(viewModel.commands.moveToTodo == nil)
        viewModel.board.selectedIssueNumber = 7
        #expect(viewModel.commands.moveToTodo != nil)
        viewModel.board.deselect()
        #expect(viewModel.commands.moveToTodo == nil)
        viewModel.board.select(7)
        #expect(viewModel.commands.moveToTodo != nil)
        viewModel.selection = .agents
        #expect(viewModel.commands.moveToTodo == nil)
        viewModel.selection = .board
        workspace.issues[repository.id]?[0].status = .todo
        #expect(viewModel.commands.moveToTodo == nil)
    }

    @Test func togglePauseFlipsWorkspace() {
        let workspace = Workspace(repositories: [repository])
        let viewModel = makeViewModel(workspace: workspace)
        viewModel.togglePause()
        #expect(workspace.isPaused)
        #expect(viewModel.isPaused)
    }
}
