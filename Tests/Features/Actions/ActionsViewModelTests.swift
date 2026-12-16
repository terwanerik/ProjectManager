import Foundation
import Testing
@testable import ProjectManager

@MainActor
struct ActionsViewModelTests {
    private let repository = DemoData.tabBook

    private let privateRepository = Repository(
        id: "o/private",
        owner: "o",
        name: "private",
        isPrivate: true,
        defaultBranch: "main"
    )

    private func makeModel(
        repository: Repository? = nil,
        workspace: Workspace = Workspace(),
        actions: MockActionsService = MockActionsService(),
        runner: MockRunnerService = MockRunnerService(),
        store: MockSettingsStore = MockSettingsStore(),
        local: MockLocalRepositoryService = MockLocalRepositoryService(),
        installer: MockWorkflowInstaller = MockWorkflowInstaller(),
        github: MockGitHubService = MockGitHubService(),
        statePollLimit: Int = 30
    ) -> DefaultActionsViewModel {
        DefaultActionsViewModel(
            workspace: workspace,
            repository: repository ?? self.repository,
            actions: actions,
            runner: runner,
            settingsStore: store,
            localRepositories: local,
            installer: installer,
            github: github,
            now: { DemoData.now },
            statePollInterval: .milliseconds(1),
            statePollLimit: statePollLimit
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
        #expect(!model.showsStart && !model.showsRestart)
        workspace.runnerStates[repository.id] = .offline
        #expect(model.showsStart)
        workspace.runnerStates[repository.id] = .busy(job: "Build")
        #expect(model.showsRestart && !model.showsStart)
    }

    @Test func enablingTheRunnerSavesAndEnsuresItRuns() async {
        let runner = MockRunnerService()
        let store = MockSettingsStore()
        let workspace = Workspace()
        workspace.settings.repositories = [
            RepositorySettings(
                repositoryID: privateRepository.id,
                runnerEnabled: false
            )
        ]
        let model = makeModel(
            repository: privateRepository,
            workspace: workspace,
            runner: runner,
            store: store
        )
        model.runnerEnabled = true
        await model.pendingSave?.value
        await model.pendingRunner?.value
        let saved = await store.settings.settings(for: privateRepository.id)
        #expect(saved.runnerEnabled)
        #expect(
            await runner.calls.contains("ensureRunning \(privateRepository.id)")
        )
        #expect(model.runnerState == .idle)
    }

    @Test func disablingTheRunnerSavesAndStopsIt() async {
        let runner = MockRunnerService()
        let store = MockSettingsStore()
        let model = makeModel(
            repository: privateRepository,
            runner: runner,
            store: store
        )
        model.runnerEnabled = false
        await model.pendingSave?.value
        await model.pendingRunner?.value
        let saved = await store.settings.settings(for: privateRepository.id)
        #expect(!saved.runnerEnabled)
        #expect(await runner.calls.contains("stop \(privateRepository.id)"))
        #expect(model.runnerState == .offline)
    }

    @Test func ensureFailureShowsTheMessage() async {
        let runner = MockRunnerService()
        await runner.setError(.registrationFailed("nope"))
        let workspace = Workspace()
        workspace.settings.repositories = [
            RepositorySettings(
                repositoryID: privateRepository.id,
                runnerEnabled: false
            )
        ]
        let model = makeModel(
            repository: privateRepository,
            workspace: workspace,
            runner: runner
        )
        model.runnerEnabled = true
        await model.pendingRunner?.value
        #expect(
            model.errorMessage
                == RunnerError.registrationFailed("nope").errorDescription
        )
    }

    @Test func publicRepositoryHasNoRunnerControls() async {
        let runner = MockRunnerService()
        let model = makeModel(runner: runner)
        #expect(!model.isPrivateRepository)
        #expect(
            model.publicRepositoryNote == ActionsStrings.publicRepositoryNote
        )
        model.runnerEnabled = false
        await model.pendingSave?.value
        #expect(model.pendingRunner == nil)
        #expect(await runner.calls.filter { $0 != "state \(repository.id)" }
            .isEmpty)
    }

    @Test func notInstalledReadsAsAutomaticWhenEnabledAndPrivate() {
        let model = makeModel(repository: privateRepository)
        #expect(
            model.runnerStatusText == ActionsStrings.installingAutomatically
        )
        let publicModel = makeModel()
        #expect(
            publicModel.runnerStatusText
                == ActionsStrings.text(for: .notInstalled)
        )
    }

    private func workspaceWithFolder() -> Workspace {
        let workspace = Workspace()
        var settings = workspace.settings
        settings.repositories.append(
            RepositorySettings(
                repositoryID: repository.id,
                localPath: "/tmp/repo"
            )
        )
        workspace.settings = settings
        return workspace
    }

    @Test func commandsWriteSettingsAndTrimEmptyToNil() async {
        let workspace = Workspace()
        let store = MockSettingsStore()
        let model = makeModel(workspace: workspace, store: store)

        model.buildCommand = "  make  "
        await model.pendingSave?.value
        model.testCommand = "make test"
        await model.pendingSave?.value
        model.publishCommand = "   "
        await model.pendingSave?.value

        let saved = await store.settings.settings(for: repository.id)
        #expect(saved.buildCommand == "make")
        #expect(saved.testCommand == "make test")
        #expect(saved.publishCommand == nil)
        #expect(model.buildCommand == "make")
        #expect(model.publishCommand.isEmpty)
    }

    @Test func detectFillsBuildAndTest() async {
        let local = MockLocalRepositoryService()
        await local.setDetected(VerifyCommands(build: "b", test: "t"))
        let model = makeModel(workspace: workspaceWithFolder(), local: local)

        await model.detectCommands()
        await model.pendingSave?.value

        #expect(model.buildCommand == "b")
        #expect(model.testCommand == "t")
        #expect(model.errorMessage == nil)
        #expect(!model.isWorking)
    }

    @Test func detectWithoutFolderSetsError() async {
        let model = makeModel()
        await model.detectCommands()
        #expect(model.errorMessage == ActionsStrings.noLocalFolder)
        #expect(!model.canInstallWorkflows)
    }

    @Test func installSendsWorkflowsAndStoresURL() async {
        let installer = MockWorkflowInstaller()
        let model = makeModel(
            workspace: workspaceWithFolder(),
            installer: installer
        )
        model.buildCommand = "b"
        model.testCommand = "t"
        await model.pendingSave?.value

        await model.installWorkflows()

        let installed = await installer.installed
        #expect(installed.count == 1)
        let paths = Set(installed.first?.keys.map { $0 } ?? [])
        #expect(paths.contains(WorkflowTemplates.buildPath))
        #expect(paths.contains(WorkflowTemplates.testPath))
        #expect(model.workflowsPullRequestURL == (await installer.url))
        #expect(model.errorMessage == nil)
    }

    @Test func installDetectsFirstWhenCommandsAreEmpty() async {
        let local = MockLocalRepositoryService()
        let installer = MockWorkflowInstaller()
        let model = makeModel(
            workspace: workspaceWithFolder(),
            local: local,
            installer: installer
        )

        await model.installWorkflows()

        #expect(model.buildCommand == "swift build")
        #expect(await local.calls.count == 1)
        #expect(await installer.installed.count == 1)
    }

    @Test func installStopsWhenDetectionFails() async {
        let local = MockLocalRepositoryService()
        await local.setDetectError(.noBuildSystem)
        let installer = MockWorkflowInstaller()
        let model = makeModel(
            workspace: workspaceWithFolder(),
            local: local,
            installer: installer
        )

        await model.installWorkflows()

        #expect(model.errorMessage != nil)
        #expect(await installer.installed.isEmpty)
        #expect(model.workflowsPullRequestURL == nil)
    }

    @Test func installerErrorSetsMessage() async {
        let installer = MockWorkflowInstaller()
        await installer.setError(.notSignedIn)
        let model = makeModel(
            workspace: workspaceWithFolder(),
            installer: installer
        )
        model.buildCommand = "b"
        await model.pendingSave?.value

        await model.installWorkflows()

        #expect(model.errorMessage == GitHubError.notSignedIn.errorDescription)
        #expect(model.workflowsPullRequestURL == nil)
        #expect(!model.isWorking)
    }

    @Test func installTitleSwitchesToUpdateForManagedWorkflows() {
        let workspace = Workspace()
        let model = makeModel(workspace: workspace)
        #expect(model.installWorkflowsTitle == ActionsStrings.addWorkflowsTitle)
        workspace.workflows[repository.id] = DemoData.workflows()[
            repository.id
        ]
        #expect(
            model.installWorkflowsTitle == ActionsStrings.updateWorkflowsTitle
        )
    }

    @Test func publishRunsShowThePublishRoleText() {
        let workspace = Workspace(workflowRuns: DemoData.workflowRuns())
        let model = makeModel(workspace: workspace)
        let publish = model.runs.first { $0.id == 1270 }
        let test = model.runs.first { $0.id == 1285 }
        #expect(publish?.roleText == "Publish")
        #expect(test?.roleText == nil)
    }

    @Test func startPollsUntilTheRunnerIsIdle() async {
        let workspace = Workspace()
        let runner = MockRunnerService()
        await runner.setScript(
            [.offline, .offline, .idle],
            for: repository.id
        )
        let model = makeModel(workspace: workspace, runner: runner)
        #expect(model.runnerProgressText == nil)
        await model.startRunner()
        #expect(workspace.runnerStates[repository.id] == .idle)
        #expect(model.runnerProgressText == nil)
        #expect(!model.isWorking)
        let reads = await runner.calls.filter { $0.hasPrefix("state") }
        #expect(reads.count == 3)
    }

    @Test func progressTextShowsWhileWorking() async {
        let runner = MockRunnerService()
        await runner.setScript(
            Array(repeating: .offline, count: 5),
            for: repository.id
        )
        let model = makeModel(runner: runner, statePollLimit: 5)
        let task = Task { await model.restartRunner() }
        await Task.yield()
        #expect(model.runnerProgressText == ActionsStrings.restartingRunner)
        await task.value
        #expect(model.runnerProgressText == nil)
    }

    @Test func pollingStopsAtTheLimit() async {
        let runner = MockRunnerService()
        await runner.setScript(
            Array(repeating: .offline, count: 20),
            for: repository.id
        )
        let model = makeModel(runner: runner, statePollLimit: 3)
        await model.startRunner()
        #expect(model.runnerState == .offline)
        let reads = await runner.calls.filter { $0.hasPrefix("state") }
        #expect(reads.count == 4)
    }
}
