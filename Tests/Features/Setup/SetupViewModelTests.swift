import Foundation
import Testing
@testable import ProjectManager

@MainActor
struct SetupViewModelTests {
    private func check(
        _ id: SetupCheckID,
        required: Bool,
        status: SetupStatus
    ) -> SetupCheck {
        SetupCheck(
            id: id,
            title: id.rawValue,
            purpose: "",
            isRequired: required,
            status: status
        )
    }

    private func makeModel(
        _ checks: [SetupCheck],
        workspace: Workspace = Workspace(),
        store: MockSettingsStore = MockSettingsStore()
    ) -> DefaultSetupViewModel {
        DefaultSetupViewModel(
            workspace: workspace,
            setupService: MockSetupService(checks: checks),
            settingsStore: store
        )
    }

    @Test func runChecksFillsChecks() async {
        let model = makeModel([
            check(.claudeCode, required: true, status: .ok(detail: "")),
        ])
        #expect(!model.hasRun)
        await model.runChecks()
        #expect(model.checks.count == 1)
        #expect(model.hasRun)
        #expect(!model.isChecking)
    }

    @Test func splitsAndHidesNotApplicable() async {
        let model = makeModel([
            check(.claudeCode, required: true, status: .ok(detail: "")),
            check(.xcode, required: false, status: .warning(detail: "")),
            check(.commitSigning, required: false, status: .notApplicable),
        ])
        await model.runChecks()
        #expect(model.requiredChecks.map(\.id) == [.claudeCode])
        #expect(model.optionalChecks.map(\.id) == [.xcode])
    }

    @Test func readyState() async {
        let model = makeModel([
            check(.claudeCode, required: true, status: .ok(detail: "")),
            check(.xcode, required: false, status: .warning(detail: "")),
        ])
        await model.runChecks()
        #expect(model.missingRequiredCount == 0)
        #expect(model.continueTitle == "Continue")
        #expect(model.summary == "Everything's ready.")
    }

    @Test func missingState() async {
        let model = makeModel([
            check(.claudeCode, required: true, status: .missing(detail: "")),
            check(.gitHubCLI, required: true, status: .missing(detail: "")),
        ])
        await model.runChecks()
        #expect(model.missingRequiredCount == 2)
        #expect(model.continueTitle == "Continue anyway")
        #expect(model.summary.contains("2"))
    }

    @Test func markCompletedPersists() async {
        let workspace = Workspace()
        let store = MockSettingsStore()
        let model = makeModel([], workspace: workspace, store: store)
        await model.markCompleted()
        #expect(workspace.settings.hasCompletedSetup)
        #expect(await store.settings.hasCompletedSetup)
    }

    @Test func oldSettingsWithoutKeyDecodeToIncomplete() throws {
        let json = """
        {"claudePath":"","rexEnabled":true,"notificationsEnabled":true,
        "launchAtLogin":true,"repositories":[]}
        """
        let settings = try JSONDecoder().decode(
            AppSettings.self,
            from: Data(json.utf8)
        )
        #expect(!settings.hasCompletedSetup)
    }
}
