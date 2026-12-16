import Foundation
import Testing
@testable import ProjectManager

@MainActor
struct RepositorySettingsViewModelTests {
    private let repository = DemoData.tabBook

    private func makeModel(
        store: MockSettingsStore = MockSettingsStore(),
        workspace: Workspace = Workspace()
    ) -> DefaultRepositorySettingsViewModel {
        DefaultRepositorySettingsViewModel(
            workspace: workspace,
            repository: repository,
            settingsStore: store,
            paths: AppPaths(
                root: URL.temporaryDirectory.appending(path: UUID().uuidString)
            )
        )
    }

    @Test func savesChangedSettingsThroughTheStore() async {
        let store = MockSettingsStore()
        let workspace = Workspace()
        let model = makeModel(store: store, workspace: workspace)
        model.settings.attemptLimit = 5
        await model.save()
        let saved = await store.settings
        #expect(saved.settings(for: repository.id).attemptLimit == 5)
        #expect(workspace.settings(for: repository.id).attemptLimit == 5)
    }

    @Test func listedUsersAreParsedOnSave() async {
        let store = MockSettingsStore()
        let model = makeModel(store: store)
        model.allowsListedOnly = true
        model.allowedUsersText = "ada, grace  linus"
        await model.save()
        let saved = await store.settings.settings(for: repository.id)
        #expect(saved.allowedUsers == .list(["ada", "grace", "linus"]))
        model.allowsListedOnly = false
        #expect(model.settings.allowedUsers == .collaborators)
    }

    @Test func saveFailureShowsMessage() async {
        let store = MockSettingsStore()
        await store.setError(.writeFailed("disk"))
        let model = makeModel(store: store)
        await model.save()
        #expect(model.errorMessage != nil)
    }

    @Test func deleteMemoryRemovesTheFolder() throws {
        let model = makeModel()
        try FileManager.default.createDirectory(
            at: model.memoryURL,
            withIntermediateDirectories: true
        )
        model.deleteMemory()
        #expect(!FileManager.default.fileExists(atPath: model.memoryURL.path))
    }
}
