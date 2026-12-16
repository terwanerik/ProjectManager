import Foundation
import Testing
@testable import ProjectManager

@MainActor
struct ShellViewModelTests {
    private let repository = DemoData.tabBook

    private func makeViewModel(
        workspace: Workspace? = nil,
        runner: MockRunnerService = MockRunnerService()
    ) -> DefaultShellViewModel {
        DefaultShellViewModel(
            workspace: workspace ?? DemoData.workspace(),
            repository: repository,
            runner: runner
        )
    }

    @Test func countsQuestionsAndActiveRuns() {
        let workspace = DemoData.workspace()
        let viewModel = makeViewModel(workspace: workspace)
        let questions = workspace.questions
            .filter { $0.repositoryID == repository.id }.count
        #expect(viewModel.badge(for: .board) == questions)
        #expect(
            viewModel.badge(for: .agents)
                == workspace.activeRuns(in: repository.id).count
        )
        #expect(viewModel.badge(for: .settings) == 0)
    }

    @Test func runnerTextPerState() {
        let workspace = Workspace(repositories: [repository])
        let viewModel = makeViewModel(workspace: workspace)
        let cases: [(RunnerState, Bool, Bool)] = [
            (.idle, true, false),
            (.busy(job: "build"), true, false),
            (.offline, false, true),
            (.failed(message: "x"), false, true),
            (.notInstalled, false, false)
        ]
        var texts: Set<String> = []
        for (state, online, restart) in cases {
            workspace.runnerStates[repository.id] = state
            let footer = viewModel.runnerFooter
            #expect(footer.isOnline == online)
            #expect(footer.canRestart == restart)
            texts.insert(footer.text)
        }
        #expect(texts.count == 4)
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
        #expect(viewModel.section(forShortcut: 5) == .settings)
        #expect(viewModel.section(forShortcut: 0) == nil)
        #expect(viewModel.section(forShortcut: 6) == nil)
    }

    @Test func newIssueSelectsBoardAndPresents() {
        let viewModel = makeViewModel()
        viewModel.selection = .agents
        viewModel.newIssue()
        #expect(viewModel.selection == .board)
        #expect(viewModel.isNewIssuePresented)
    }

    @Test func togglePauseFlipsWorkspace() {
        let workspace = Workspace(repositories: [repository])
        let viewModel = makeViewModel(workspace: workspace)
        viewModel.togglePause()
        #expect(workspace.isPaused)
        #expect(viewModel.isPaused)
    }

    @Test func restartRefreshesRunnerState() async {
        let workspace = Workspace(
            repositories: [repository],
            runnerStates: [repository.id: .offline]
        )
        let runner = MockRunnerService(states: [repository.id: .offline])
        let viewModel = makeViewModel(workspace: workspace, runner: runner)
        await viewModel.restartRunner()
        #expect(workspace.runnerStates[repository.id] == .idle)
        #expect(viewModel.errorMessage == nil)
    }

    @Test func restartFailureSetsErrorMessage() async {
        let runner = MockRunnerService()
        await runner.setError(.launchFailed("boom"))
        let viewModel = makeViewModel(runner: runner)
        await viewModel.restartRunner()
        #expect(viewModel.errorMessage != nil)
    }
}
