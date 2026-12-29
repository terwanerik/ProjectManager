import Foundation

/// Builds ViewModels from the demo data and Phase 1 mocks, for previews.
@MainActor
public enum BoardPreviewSupport {
    public static func viewModel(
        workspace: Workspace = DemoData.workspace(),
        repository: Repository = DemoData.fieldnote
    ) -> DefaultBoardViewModel {
        DefaultBoardViewModel(
            workspace: workspace,
            repository: repository,
            github: MockGitHubService(),
            settingsStore: MockSettingsStore(),
            sync: MockIssueSyncService(),
            runner: MockAgentRunner(),
            now: { DemoData.now }
        )
    }

    /// The demo board with issue #142 selected, with a description and a
    /// conversation of three comments.
    public static func selectedViewModel() -> DefaultBoardViewModel {
        let workspace = DemoData.workspace()
        let repositoryID = DemoData.fieldnote.id
        if let index = workspace.issues[repositoryID]?
            .firstIndex(where: { $0.number == 142 })
        {
            workspace.issues[repositoryID, default: []][index].body = """
                ## Problem
                The cursor jumps after `paste()` is called.

                **Steps:**
                - open a long note
                - paste some text
                - keep typing

                ```
                editor.paste()
                editor.type()
                ```
                """
        }
        let marker = AgentMarker(role: .code, runID: DemoData.uuid(7))
        workspace.comments[repositoryID] = [
            142: [
                comment(1, "sam-rivera", "Seen this on **iOS 26** too.", 120),
                comment(
                    2,
                    "sam-rivera",
                    marker.stamp("I can reproduce it, fixing `paste()`."),
                    60
                ),
                comment(3, "sam-rivera", "Thanks, looking forward to it.", 5)
            ]
        ]
        let viewModel = viewModel(workspace: workspace)
        viewModel.select(142)
        return viewModel
    }

    /// The demo board with a group of the two Todo issues, the first one
    /// checked and the second one selected.
    public static func groupedViewModel() -> DefaultBoardViewModel {
        let workspace = DemoData.workspace()
        var settings = workspace.settings.settings(for: DemoData.fieldnote.id)
        settings.stacks = [
            IssueStack(name: "offline", issues: [147, 144])
        ]
        var all = workspace.settings
        all.repositories.removeAll { $0.repositoryID == settings.repositoryID }
        all.repositories.append(settings)
        workspace.settings = all
        let viewModel = viewModel(workspace: workspace)
        viewModel.toggleChecked(147)
        viewModel.select(144)
        return viewModel
    }

    private static func comment(
        _ id: Int,
        _ author: String,
        _ body: String,
        _ minutesAgo: Double
    ) -> Comment {
        Comment(
            id: id,
            issueNumber: 142,
            author: author,
            body: body,
            createdAt: DemoData.ago(minutes: minutesAgo)
        )
    }

    /// A repository that has not synced yet and has no issues.
    public static func loadingViewModel() -> DefaultBoardViewModel {
        viewModel(
            workspace: Workspace(
                repositories: [DemoData.fieldnote],
                syncErrors: [DemoData.fieldnote.id: "Offline"]
            )
        )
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
            repositoryID: DemoData.fieldnote.id,
            title: long,
            body: long + long + long,
            author: "someone-with-a-long-name",
            status: .todo,
            labels: ["documentation", IssueLabel.ready],
            assignees: ["someone-with-a-long-name", "another-long-name"],
            updatedAt: DemoData.now
        )
        let longComment = Comment(
            id: 1,
            issueNumber: issue.number,
            author: "someone-with-a-long-name",
            body: long + long,
            createdAt: DemoData.ago(minutes: 30)
        )
        let workspace = Workspace(
            account: "sam-rivera",
            repositories: [DemoData.fieldnote],
            issues: [DemoData.fieldnote.id: [issue]],
            comments: [DemoData.fieldnote.id: [issue.number: [longComment]]]
        )
        let viewModel = viewModel(workspace: workspace)
        viewModel.select(issue.number)
        return viewModel
    }
}
