import Testing
@testable import ProjectManager

@MainActor
struct AppSettingsViewModelTests {
    @Test func changesWriteThroughToWorkspaceAndStore() async {
        let store = MockSettingsStore()
        let workspace = Workspace()
        let model = DefaultAppSettingsViewModel(
            workspace: workspace,
            settingsStore: store,
            coordinator: MockCoordinatorService()
        )
        model.claudePath = "/bin/claude"
        model.notificationsEnabled = false
        await model.save()
        #expect(workspace.settings.claudePath == "/bin/claude")
        #expect(await store.settings.notificationsEnabled == false)
    }

    @Test func accountAndRexStatus() async {
        let workspace = Workspace(account: "me")
        let model = DefaultAppSettingsViewModel(
            workspace: workspace,
            settingsStore: MockSettingsStore(),
            coordinator: MockCoordinatorService(available: false)
        )
        #expect(model.isSignedIn)
        let before = model.rexStatusText
        await model.refresh()
        #expect(model.rexStatusText != before)
    }
}
