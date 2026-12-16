import Foundation

/// Builds ViewModels from the demo data and Phase 1 mocks, for previews.
@MainActor
public enum BoardPreviewSupport {
    public static func viewModel(
        workspace: Workspace = DemoData.workspace(),
        repository: Repository = DemoData.tabBook
    ) -> DefaultBoardViewModel {
        DefaultBoardViewModel(
            workspace: workspace,
            repository: repository,
            github: MockGitHubService(),
            settingsStore: MockSettingsStore()
        )
    }

    /// The demo board with issue #142 selected.
    public static func selectedViewModel() -> DefaultBoardViewModel {
        let viewModel = viewModel()
        viewModel.select(142)
        return viewModel
    }

    /// A workspace of one repository with very long strings.
    public static func longStringsViewModel() -> DefaultBoardViewModel {
        let long = String(
            repeating: "A very long issue title that keeps going. ",
            count: 4
        )
        let issue = Issue(
            number: 99_999,
            nodeID: "long",
            repositoryID: DemoData.tabBook.id,
            title: long,
            body: long,
            author: "someone-with-a-long-name",
            status: .todo,
            labels: ["documentation", IssueLabel.ready],
            assignees: ["someone-with-a-long-name", "another-long-name"],
            updatedAt: DemoData.now
        )
        let workspace = Workspace(
            account: "terwanerik",
            repositories: [DemoData.tabBook],
            issues: [DemoData.tabBook.id: [issue]]
        )
        let viewModel = viewModel(workspace: workspace)
        viewModel.select(issue.number)
        return viewModel
    }
}
