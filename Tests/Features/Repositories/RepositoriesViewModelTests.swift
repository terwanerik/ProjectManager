import Foundation
import Testing
@testable import ProjectManager

@MainActor
struct RepositoriesViewModelTests {
    private let tracked = Repository(
        id: "o/tracked",
        owner: "o",
        name: "tracked",
        isPrivate: false,
        defaultBranch: "main"
    )
    private let other = Repository(
        id: "o/other",
        owner: "o",
        name: "other",
        isPrivate: true,
        defaultBranch: "main"
    )

    private func make(
        store: MockSettingsStore = MockSettingsStore()
    ) -> (DefaultRepositoriesViewModel, Workspace) {
        let workspace = Workspace(
            account: "me",
            repositories: [tracked],
            available: [other],
            runnerStates: [tracked.id: .idle]
        )
        return (
            DefaultRepositoriesViewModel(
                workspace: workspace,
                settingsStore: store
            ),
            workspace
        )
    }

    @Test func rowsCountOpenIssuesAndQuestions() {
        let (viewModel, workspace) = make()
        workspace.issues[tracked.id] = [
            issue(1, .todo),
            issue(2, .inProgress),
            issue(3, .done)
        ]
        workspace.questions = [
            Question(
                id: 1,
                repositoryID: tracked.id,
                issueNumber: 2,
                role: .code,
                prompt: "?",
                options: [],
                kind: .answer
            )
        ]
        let row = viewModel.rows.first
        #expect(row?.openIssues == 2)
        #expect(row?.questions == 1)
        #expect(row?.runningAgents == 0)
        #expect(row?.runner == "Idle")
    }

    @Test func availableShowsVisibility() {
        let (viewModel, _) = make()
        #expect(viewModel.available.map(\.visibility) == ["Private"])
    }

    @Test func addTracksRepositoryWithDefaultSettings() async {
        let store = MockSettingsStore()
        let (viewModel, workspace) = make(store: store)
        let added = await viewModel.add(other)
        #expect(added)
        #expect(workspace.repositories.map(\.id) == [tracked.id, other.id])
        #expect(workspace.available.isEmpty)
        #expect(
            workspace.settings.repositories.map(\.repositoryID) == [other.id]
        )
        #expect(await store.calls.contains("save"))
        #expect(
            await store.settings.repositories.map(\.repositoryID)
                == [other.id]
        )
    }

    @Test func failedSaveKeepsRepositoryAvailable() async {
        let store = MockSettingsStore()
        await store.setError(.writeFailed("disk"))
        let (viewModel, workspace) = make(store: store)
        let added = await viewModel.add(other)
        #expect(!added)
        #expect(workspace.repositories.map(\.id) == [tracked.id])
        #expect(workspace.available.map(\.id) == [other.id])
        #expect(viewModel.errorMessage != nil)
    }

    private func issue(
        _ number: Int,
        _ status: IssueStatus
    ) -> ProjectManager.Issue {
        ProjectManager.Issue(
            number: number,
            nodeID: "n\(number)",
            repositoryID: tracked.id,
            title: "t",
            body: "",
            author: "me",
            status: status,
            labels: [],
            assignees: [],
            updatedAt: Date(timeIntervalSince1970: 0)
        )
    }
}
