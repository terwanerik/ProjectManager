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
        store: MockSettingsStore = MockSettingsStore(),
        local: MockLocalRepositoryService = MockLocalRepositoryService(),
        github: MockGitHubService? = nil,
        runner: MockRunnerService = MockRunnerService()
    ) -> (DefaultRepositoriesViewModel, Workspace) {
        let workspace = Workspace(
            account: "me",
            repositories: [tracked],
            runnerStates: [tracked.id: .idle]
        )
        return (
            DefaultRepositoriesViewModel(
                workspace: workspace,
                settingsStore: store,
                github: github ?? MockGitHubService(
                    repositories: [tracked, other]
                ),
                localRepositories: local,
                runner: runner,
                coordinator: MockCoordinatorService()
            ),
            workspace
        )
    }

    @Test func showsTheGridFirst() {
        #expect(make().0.selection == .repositories)
    }

    @Test func settingsViewModelWritesToTheSameWorkspace() {
        let (viewModel, workspace) = make()
        viewModel.makeAppSettingsViewModel().cooldownSeconds = 900
        #expect(workspace.settings.cooldownSeconds == 900)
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

    private func folder(
        _ id: String,
        root: String = "/work/repo"
    ) -> MockLocalRepositoryService {
        MockLocalRepositoryService(
            result: LocalRepository(root: URL(filePath: root), gitHubID: id)
        )
    }

    @Test func rowIsLoadingUntilSyncedOrIssuesArrive() {
        let (viewModel, workspace) = make()
        #expect(viewModel.rows.first?.isLoading == true)
        workspace.issues[tracked.id] = [issue(1, .todo)]
        #expect(viewModel.rows.first?.isLoading == false)
        workspace.issues[tracked.id] = []
        workspace.syncedRepositories.insert(tracked.id)
        #expect(viewModel.rows.first?.isLoading == false)
    }

    @Test func addingANewFolderTracksTheRepositoryWithItsPath() async {
        let store = MockSettingsStore()
        let (viewModel, workspace) = make(
            store: store,
            local: folder("o/other")
        )
        let added = await viewModel.addFolder(URL(filePath: "/work/repo"))
        #expect(added?.id == other.id)
        #expect(workspace.repositories.map(\.id) == [tracked.id, other.id])
        #expect(
            workspace.settings.settings(for: other.id).localPath
                == "/work/repo"
        )
        let saved = await store.settings.settings(for: other.id)
        #expect(saved.localPath == "/work/repo")
    }

    @Test func alreadyTrackedRepositoryOnlyGetsItsPath() async {
        let store = MockSettingsStore()
        let (viewModel, workspace) = make(
            store: store,
            local: folder("O/Tracked")
        )
        let added = await viewModel.addFolder(URL(filePath: "/work/repo"))
        #expect(added?.id == tracked.id)
        #expect(workspace.repositories.map(\.id) == [tracked.id])
        #expect(
            workspace.settings.settings(for: tracked.id).localPath
                == "/work/repo"
        )
        #expect(await store.calls.contains("save"))
    }

    @Test func inspectErrorSetsErrorMessage() async {
        let local = MockLocalRepositoryService(error: .notARepository)
        let (viewModel, workspace) = make(local: local)
        let added = await viewModel.addFolder(URL(filePath: "/work/repo"))
        #expect(added == nil)
        #expect(
            viewModel.errorMessage
                == LocalRepositoryError.notARepository.errorDescription
        )
        #expect(workspace.repositories.map(\.id) == [tracked.id])
    }

    @Test func gitHubErrorSetsErrorMessage() async {
        let github = MockGitHubService()
        await github.setError(.offline)
        let (viewModel, workspace) = make(
            local: folder("o/other"),
            github: github
        )
        let added = await viewModel.addFolder(URL(filePath: "/work/repo"))
        #expect(added == nil)
        #expect(viewModel.errorMessage == GitHubError.offline.errorDescription)
        #expect(workspace.repositories.map(\.id) == [tracked.id])
    }

    @Test func failedSaveKeepsRepositoryUntracked() async {
        let store = MockSettingsStore()
        await store.setError(.writeFailed("disk"))
        let (viewModel, workspace) = make(
            store: store,
            local: folder("o/other")
        )
        let added = await viewModel.addFolder(URL(filePath: "/work/repo"))
        #expect(added == nil)
        #expect(workspace.repositories.map(\.id) == [tracked.id])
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

    @Test func requestRemovalSetsTheFlags() {
        let (viewModel, _) = make()
        viewModel.requestRemoval(of: tracked)
        #expect(viewModel.repositoryPendingRemoval == tracked)
        #expect(viewModel.isConfirmingRemoval)
        #expect(viewModel.removalTitle.contains("tracked"))
    }

    @Test func confirmRemovalDropsTheRepositoryAndItsState() async {
        let store = MockSettingsStore()
        let runner = MockRunnerService()
        let (viewModel, workspace) = make(store: store, runner: runner)
        workspace.settings.repositories = [
            .defaults(for: tracked.id),
            .defaults(for: other.id)
        ]
        workspace.issues[tracked.id] = [issue(1, .todo)]
        workspace.syncedRepositories = [tracked.id]
        workspace.syncErrors[tracked.id] = "x"

        viewModel.requestRemoval(of: tracked)
        await viewModel.confirmRemoval()

        #expect(workspace.repositories.isEmpty)
        #expect(workspace.issues[tracked.id] == nil)
        #expect(workspace.runnerStates[tracked.id] == nil)
        #expect(workspace.syncErrors[tracked.id] == nil)
        #expect(workspace.syncedRepositories.isEmpty)
        #expect(workspace.settings.repositories.map(\.repositoryID)
            == [other.id])
        let saved = await store.settings.repositories.map(\.repositoryID)
        #expect(saved == [other.id])
        #expect(await runner.calls.contains("stop \(tracked.id)"))
        #expect(viewModel.repositoryPendingRemoval == nil)
        #expect(!viewModel.isConfirmingRemoval)
    }

    @Test func removalSaveFailureKeepsTheRepository() async {
        let store = MockSettingsStore()
        await store.setError(.writeFailed("boom"))
        let runner = MockRunnerService()
        let (viewModel, workspace) = make(store: store, runner: runner)
        viewModel.requestRemoval(of: tracked)
        await viewModel.confirmRemoval()
        #expect(viewModel.errorMessage != nil)
        #expect(workspace.repositories == [tracked])
        #expect(await runner.calls.isEmpty)
    }
}
