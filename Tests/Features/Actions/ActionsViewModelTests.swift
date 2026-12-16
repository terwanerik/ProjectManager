import Foundation
import Testing
@testable import ProjectManager

@MainActor
struct ActionsViewModelTests {
    private let repository = DemoData.tabBook

    private func makeModel(
        workspace: Workspace = Workspace(),
        actions: MockActionsService = MockActionsService(),
        runner: MockRunnerService = MockRunnerService(),
        store: MockSettingsStore = MockSettingsStore()
    ) -> DefaultActionsViewModel {
        DefaultActionsViewModel(
            workspace: workspace,
            repository: repository,
            actions: actions,
            runner: runner,
            settingsStore: store,
            now: { DemoData.now }
        )
    }

    @Test func togglesSaveSettings() async throws {
        let workspace = DemoData.workspace()
        let store = MockSettingsStore()
        let model = makeModel(workspace: workspace, store: store)

        model.autoPublish = true
        await model.pendingSave?.value
        model.requireWorkflowApproval = false
        await model.pendingSave?.value

        let saved = await store.settings.settings(for: repository.id)
        #expect(saved.autoPublish)
        #expect(!saved.requireWorkflowApproval)
        #expect(model.autoPublish)
        #expect(!model.requireWorkflowApproval)
        #expect(await store.calls == ["save", "save"])
    }

    @Test func refreshLoadsRunsWorkflowsAndRunner() async {
        let workspace = Workspace()
        let actions = MockActionsService(
            workflows: DemoData.workflows(),
            runs: DemoData.workflowRuns()
        )
        let runner = MockRunnerService(states: [repository.id: .idle])
        let model = makeModel(
            workspace: workspace,
            actions: actions,
            runner: runner
        )

        await model.refresh()

        #expect(model.runs.count == 6)
        #expect(model.runs.first?.id == 1285)
        #expect(model.workflows.count == 3)
        #expect(model.runnerState == .idle)
        #expect(model.subtitle == ActionsStrings.subtitle(workflows: 3))
        #expect(model.errorMessage == nil)
    }

    @Test func rowsShowBranchPullRequestAndStatus() async {
        let workspace = Workspace(workflowRuns: DemoData.workflowRuns())
        let model = makeModel(workspace: workspace)
        let running = model.runs.first { $0.id == 1285 }
        let failed = model.runs.first { $0.id == 1284 }
        let publish = model.runs.first { $0.id == 1270 }
        #expect(running?.status == .running)
        #expect(running?.reference == "issue/138-album-art · #58")
        #expect(running?.role == .test)
        #expect(failed?.status == .failed)
        #expect(publish?.reference == "main")
        #expect(publish?.role == nil)
    }

    @Test func refreshErrorBecomesMessage() async {
        let actions = MockActionsService()
        await actions.setError(.notSignedIn)
        let model = makeModel(actions: actions)
        await model.refresh()
        #expect(model.errorMessage == ActionsError.notSignedIn.errorDescription)
    }

    @Test func runnerButtonsFollowTheState() async {
        let workspace = Workspace()
        let model = makeModel(workspace: workspace)
        #expect(model.showsInstall && !model.showsStart && !model.showsRestart)
        workspace.runnerStates[repository.id] = .offline
        #expect(model.showsStart && !model.showsInstall)
        workspace.runnerStates[repository.id] = .busy(job: "Build")
        #expect(model.showsRestart && !model.showsStart)
    }

    @Test func installFailureShowsMessageAndInstallSucceeds() async {
        let runner = MockRunnerService()
        let model = makeModel(runner: runner)
        await runner.setError(.publicRepository)
        await model.installRunner()
        #expect(
            model.errorMessage == RunnerError.publicRepository.errorDescription
        )
        await runner.setError(nil)
        await model.installRunner()
        #expect(model.errorMessage == nil)
        #expect(model.runnerState == .idle)
        #expect(await runner.calls.contains("install \(repository.id)"))
    }
}
