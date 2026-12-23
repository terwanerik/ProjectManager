import Foundation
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
            coordinator: MockCoordinatorService(),
            updates: MockUpdateService()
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
            coordinator: MockCoordinatorService(available: false),
            updates: MockUpdateService()
        )
        #expect(model.isSignedIn)
        let before = model.rexStatusText
        await model.refresh()
        #expect(model.rexStatusText != before)
    }

    @Test func automaticUpdatesReadAndWriteThroughTheService() {
        let updates = MockUpdateService(automaticallyChecks: false)
        let model = DefaultAppSettingsViewModel(
            workspace: Workspace(),
            settingsStore: MockSettingsStore(),
            coordinator: MockCoordinatorService(),
            updates: updates
        )
        #expect(model.automaticallyChecksForUpdates == false)
        model.automaticallyChecksForUpdates = true
        #expect(updates.automaticallyChecks)
        updates.automaticallyChecks = false
        #expect(model.automaticallyChecksForUpdates == false)
    }

    private func makeModel(
        workspace: Workspace = Workspace()
    ) -> DefaultAppSettingsViewModel {
        DefaultAppSettingsViewModel(
            workspace: workspace,
            settingsStore: MockSettingsStore(),
            coordinator: MockCoordinatorService(),
            updates: MockUpdateService()
        )
    }

    @Test func usageLimitDefaultsToEightyWithinRange() {
        let model = makeModel()
        #expect(model.usageLimitPercent == 80)
        #expect(model.usageLimitRange == 20...100)
        #expect(model.usageLimitStep == 5)
    }

    @Test func usageLimitWritesThroughAndClamps() {
        let workspace = Workspace()
        let model = makeModel(workspace: workspace)
        model.usageLimitPercent = 65
        #expect(workspace.settings.usageLimitPercent == 65)
        model.usageLimitPercent = 5
        #expect(workspace.settings.usageLimitPercent == 20)
        model.usageLimitPercent = 150
        #expect(workspace.settings.usageLimitPercent == 100)
    }

    @Test func usageLimitTextNamesThePercent() {
        let model = makeModel()
        model.usageLimitPercent = 75
        #expect(model.usageLimitValueText.contains("75"))
        #expect(model.usageLimitText.contains(model.usageLimitValueText))
    }

    @Test func overrideToggleSetsAndClearsTheSettings() {
        let reset = Date.now.addingTimeInterval(3600)
        let workspace = Workspace()
        workspace.usage = ClaudeUsage(
            session: UsageWindow(percent: 90, resetsAt: reset)
        )
        let model = makeModel(workspace: workspace)
        #expect(model.usageOverrideActive == false)
        model.usageOverrideActive = true
        #expect(model.usageOverrideActive)
        #expect(workspace.settings.usageOverrideUntil == reset)
        #expect(workspace.settings.usageOverrideStartPercent == 90)
        model.usageOverrideActive = false
        #expect(model.usageOverrideActive == false)
        #expect(workspace.settings.usageOverrideUntil == nil)
        #expect(workspace.settings.usageOverrideStartPercent == nil)
    }

    @Test func overrideWithoutKnownUsageLastsUntilCleared() {
        let workspace = Workspace()
        let model = makeModel(workspace: workspace)
        model.usageOverrideActive = true
        #expect(workspace.settings.usageOverrideUntil == .distantFuture)
        #expect(workspace.settings.usageOverrideStartPercent == nil)
        #expect(model.usageOverrideActive)
    }
}
