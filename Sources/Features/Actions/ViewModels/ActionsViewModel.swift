import Foundation
import Observation

@MainActor
public protocol ActionsViewModel: AnyObject, Observable {
    var title: String { get }
    var subtitle: String { get }
    var runs: [ActionsRunRow] { get }
    var workflows: [WorkflowFile] { get }
    var runnerState: RunnerState { get }
    var runnerStatusText: String { get }
    /// False for public repositories: they never get a runner.
    var isPrivateRepository: Bool { get }
    var runnerEnabled: Bool { get set }
    var showsStart: Bool { get }
    var showsRestart: Bool { get }
    var isWorking: Bool { get }
    /// "Installing runner…" and the like while working, otherwise nil.
    var runnerProgressText: String? { get }
    var autoPublish: Bool { get set }
    var requireWorkflowApproval: Bool { get set }
    var errorMessage: String? { get set }
    var buildCommand: String { get set }
    var testCommand: String { get set }
    var publishCommand: String { get set }
    var workflowsPullRequestURL: URL? { get }
    var canInstallWorkflows: Bool { get }

    var verificationHeader: String { get }
    var buildCommandTitle: String { get }
    var testCommandTitle: String { get }
    var publishCommandTitle: String { get }
    var publishCommandHint: String { get }
    var commandPlaceholder: String { get }
    var detectTitle: String { get }
    var installWorkflowsTitle: String { get }
    var openPullRequestTitle: String { get }
    var workflowsHint: String { get }

    var runsHeader: String { get }
    var emptyRunsTitle: String { get }
    var workflowColumn: String { get }
    var roleColumn: String { get }
    var referenceColumn: String { get }
    var statusColumn: String { get }
    var startedColumn: String { get }
    var runnerHeader: String { get }
    var runnerLabel: String { get }
    var runnerEnabledTitle: String { get }
    var publicRepositoryNote: String { get }
    var startTitle: String { get }
    var restartTitle: String { get }
    var optionsHeader: String { get }
    var autoPublishTitle: String { get }
    var requireApprovalTitle: String { get }
    var workflowsHeader: String { get }
    var managedLabel: String { get }

    func refresh() async
    func startRunner() async
    func restartRunner() async
    func detectCommands() async
    func installWorkflows() async
}

@Observable
public final class DefaultActionsViewModel: ActionsViewModel {
    private let workspace: Workspace
    private let repository: Repository
    private let actions: any ActionsService
    private let runner: any RunnerService
    private let settingsStore: any SettingsStore
    private let localRepositories: any LocalRepositoryService
    private let installer: any WorkflowInstaller
    private let github: any GitHubService
    private let now: () -> Date
    private let statePollInterval: Duration
    private let statePollLimit: Int

    /// The last save started by a toggle; tests await it.
    @ObservationIgnored
    public private(set) var pendingSave: Task<Void, Never>?
    /// The runner start or stop started by the toggle; tests await it.
    @ObservationIgnored
    public private(set) var pendingRunner: Task<Void, Never>?

    public var isWorking = false
    public private(set) var runnerProgressText: String?
    public var errorMessage: String?
    public private(set) var workflowsPullRequestURL: URL?

    public init(
        workspace: Workspace,
        repository: Repository,
        actions: any ActionsService,
        runner: any RunnerService,
        settingsStore: any SettingsStore,
        localRepositories: any LocalRepositoryService,
        installer: any WorkflowInstaller,
        github: any GitHubService,
        now: @escaping () -> Date = { Date() },
        statePollInterval: Duration = .seconds(1),
        statePollLimit: Int = 30
    ) {
        self.workspace = workspace
        self.repository = repository
        self.actions = actions
        self.runner = runner
        self.settingsStore = settingsStore
        self.localRepositories = localRepositories
        self.installer = installer
        self.github = github
        self.now = now
        self.statePollInterval = statePollInterval
        self.statePollLimit = statePollLimit
    }

    public var title: String { ActionsStrings.title }

    public var subtitle: String {
        ActionsStrings.subtitle(workflows: workflows.count)
    }

    public var runs: [ActionsRunRow] {
        let date = now()
        return (workspace.workflowRuns[repository.id] ?? [])
            .sorted { $0.createdAt > $1.createdAt }
            .map { ActionsRunRow(run: $0, now: date) }
    }

    public var workflows: [WorkflowFile] {
        workspace.workflows[repository.id] ?? []
    }

    public var runnerState: RunnerState {
        workspace.runnerStates[repository.id] ?? .notInstalled
    }

    public var runnerStatusText: String {
        if runnerState == .notInstalled, runnerEnabled, isPrivateRepository {
            return ActionsStrings.installingAutomatically
        }
        return ActionsStrings.text(for: runnerState)
    }

    public var isPrivateRepository: Bool { repository.isPrivate }

    public var runnerEnabled: Bool {
        get { workspace.settings(for: repository.id).runnerEnabled }
        set {
            guard newValue != runnerEnabled else { return }
            update { $0.runnerEnabled = newValue }
            guard isPrivateRepository else { return }
            pendingRunner = Task { [weak self] in
                if newValue {
                    await self?.perform(.ensure)
                } else {
                    await self?.stopRunner()
                }
            }
        }
    }

    public var showsStart: Bool {
        switch runnerState {
        case .offline: true
        default: false
        }
    }

    public var showsRestart: Bool {
        switch runnerState {
        case .idle, .busy, .failed: true
        default: false
        }
    }

    public var autoPublish: Bool {
        get { workspace.settings(for: repository.id).autoPublish }
        set { update { $0.autoPublish = newValue } }
    }

    public var requireWorkflowApproval: Bool {
        get {
            workspace.settings(for: repository.id).requireWorkflowApproval
        }
        set { update { $0.requireWorkflowApproval = newValue } }
    }

    public var buildCommand: String {
        get { workspace.settings(for: repository.id).buildCommand ?? "" }
        set { update { $0.buildCommand = Self.filled(newValue) } }
    }

    public var testCommand: String {
        get { workspace.settings(for: repository.id).testCommand ?? "" }
        set { update { $0.testCommand = Self.filled(newValue) } }
    }

    public var publishCommand: String {
        get { workspace.settings(for: repository.id).publishCommand ?? "" }
        set { update { $0.publishCommand = Self.filled(newValue) } }
    }

    public var canInstallWorkflows: Bool {
        !isWorking
            && workspace.settings(for: repository.id).localPath != nil
    }

    private static func filled(_ text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    public var runsHeader: String { ActionsStrings.runsHeader }
    public var emptyRunsTitle: String { ActionsStrings.emptyRunsTitle }
    public var workflowColumn: String { ActionsStrings.workflowColumn }
    public var roleColumn: String { ActionsStrings.roleColumn }
    public var referenceColumn: String { ActionsStrings.referenceColumn }
    public var statusColumn: String { ActionsStrings.statusColumn }
    public var startedColumn: String { ActionsStrings.startedColumn }
    public var runnerHeader: String { ActionsStrings.runnerHeader }
    public var runnerLabel: String { ActionsStrings.runnerLabel }
    public var runnerEnabledTitle: String {
        ActionsStrings.runnerEnabledTitle
    }
    public var publicRepositoryNote: String {
        ActionsStrings.publicRepositoryNote
    }
    public var startTitle: String { ActionsStrings.startTitle }
    public var restartTitle: String { ActionsStrings.restartTitle }
    public var optionsHeader: String { ActionsStrings.optionsHeader }
    public var autoPublishTitle: String { ActionsStrings.autoPublishTitle }
    public var workflowsHeader: String { ActionsStrings.workflowsHeader }
    public var managedLabel: String { ActionsStrings.managedLabel }
    public var requireApprovalTitle: String {
        ActionsStrings.requireApprovalTitle
    }

    public var verificationHeader: String {
        ActionsStrings.verificationHeader
    }
    public var buildCommandTitle: String { ActionsStrings.buildCommandTitle }
    public var testCommandTitle: String { ActionsStrings.testCommandTitle }
    public var publishCommandTitle: String {
        ActionsStrings.publishCommandTitle
    }
    public var publishCommandHint: String {
        ActionsStrings.publishCommandHint
    }
    public var commandPlaceholder: String { ActionsStrings.commandPlaceholder }
    public var detectTitle: String { ActionsStrings.detectTitle }
    public var openPullRequestTitle: String {
        ActionsStrings.openPullRequestTitle
    }
    public var workflowsHint: String { ActionsStrings.workflowsHint }
    public var installWorkflowsTitle: String {
        workflows.contains {
            $0.isManaged && [
                WorkflowTemplates.buildPath,
                WorkflowTemplates.testPath
            ].contains($0.path)
        }
            ? ActionsStrings.updateWorkflowsTitle
            : ActionsStrings.addWorkflowsTitle
    }

    public func refresh() async {
        do {
            let files = try await actions.workflows(in: repository)
            let runs = try await actions.runs(in: repository)
            workspace.workflows[repository.id] = files
            workspace.workflowRuns[repository.id] = runs
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
        workspace.runnerStates[repository.id] =
            await runner.state(for: repository)
    }

    public func detectCommands() async {
        isWorking = true
        defer { isWorking = false }
        _ = await detect()
    }

    /// Fills the build and test commands. False when it failed.
    private func detect() async -> Bool {
        guard let path = workspace.settings(for: repository.id).localPath
        else {
            errorMessage = ActionsStrings.noLocalFolder
            return false
        }
        do {
            let found = try await localRepositories.detectCommands(
                in: URL(filePath: path)
            )
            update {
                $0.buildCommand = Self.filled(found.build)
                $0.testCommand = Self.filled(found.test)
            }
            errorMessage = nil
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    public func installWorkflows() async {
        isWorking = true
        defer { isWorking = false }
        let current = workspace.settings(for: repository.id)
        if current.buildCommand == nil && current.testCommand == nil {
            guard await detect() else { return }
        }
        do {
            let head = try await github.defaultBranch(of: repository)
            let files = WorkflowTemplates.files(
                for: workspace.settings(for: repository.id),
                defaultBranch: head.name
            )
            workflowsPullRequestURL = try await installer.install(
                files,
                in: repository
            )
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    public func startRunner() async { await perform(.start) }
    public func restartRunner() async { await perform(.restart) }

    private enum RunnerAction {
        case ensure, start, restart
    }

    private func perform(_ action: RunnerAction) async {
        isWorking = true
        runnerProgressText = switch action {
        case .ensure, .start: ActionsStrings.startingRunner
        case .restart: ActionsStrings.restartingRunner
        }
        defer {
            isWorking = false
            runnerProgressText = nil
        }
        do {
            switch action {
            case .ensure: try await runner.ensureRunning(for: repository)
            case .start: try await runner.start(for: repository)
            case .restart: try await runner.restart(for: repository)
            }
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
            workspace.runnerStates[repository.id] =
                await runner.state(for: repository)
            return
        }
        await workspace.pollRunnerState(
            for: repository,
            using: runner,
            interval: statePollInterval,
            limit: statePollLimit
        )
    }

    private func stopRunner() async {
        await runner.stop(for: repository)
        workspace.runnerStates[repository.id] =
            await runner.state(for: repository)
    }

    private func update(_ change: (inout RepositorySettings) -> Void) {
        var settings = workspace.settings
        var current = settings.settings(for: repository.id)
        change(&current)
        if let index = settings.repositories.firstIndex(
            where: { $0.repositoryID == repository.id }
        ) {
            settings.repositories[index] = current
        } else {
            settings.repositories.append(current)
        }
        workspace.settings = settings
        let store = settingsStore
        pendingSave = Task { [weak self] in
            do {
                try await store.save(settings)
            } catch {
                self?.errorMessage = error.localizedDescription
            }
        }
    }
}

@Observable
public final class MockActionsViewModel: ActionsViewModel {
    public var title = ActionsStrings.title
    public var subtitle = ActionsStrings.subtitle(workflows: 0)
    public var runs: [ActionsRunRow]
    public var workflows: [WorkflowFile]
    public var runnerState: RunnerState
    public var isPrivateRepository: Bool
    public var runnerEnabled: Bool
    public var isWorking = false
    public var runnerProgressText: String?
    public var autoPublish: Bool
    public var requireWorkflowApproval: Bool
    public var errorMessage: String?
    public var buildCommand: String
    public var testCommand: String
    public var publishCommand: String
    public var workflowsPullRequestURL: URL?
    public var canInstallWorkflows: Bool
    public private(set) var detectCalls = 0
    public private(set) var installWorkflowsCalls = 0

    public init(
        runs: [ActionsRunRow] = [],
        workflows: [WorkflowFile] = [],
        runnerState: RunnerState = .notInstalled,
        isPrivateRepository: Bool = true,
        runnerEnabled: Bool = true,
        autoPublish: Bool = false,
        requireWorkflowApproval: Bool = true,
        errorMessage: String? = nil,
        buildCommand: String = "",
        testCommand: String = "",
        publishCommand: String = "",
        workflowsPullRequestURL: URL? = nil,
        canInstallWorkflows: Bool = true
    ) {
        self.buildCommand = buildCommand
        self.testCommand = testCommand
        self.publishCommand = publishCommand
        self.workflowsPullRequestURL = workflowsPullRequestURL
        self.canInstallWorkflows = canInstallWorkflows
        self.runs = runs
        self.workflows = workflows
        self.runnerState = runnerState
        self.isPrivateRepository = isPrivateRepository
        self.runnerEnabled = runnerEnabled
        self.autoPublish = autoPublish
        self.requireWorkflowApproval = requireWorkflowApproval
        self.errorMessage = errorMessage
        subtitle = ActionsStrings.subtitle(workflows: workflows.count)
    }

    /// The screenshot sample for one repository.
    public convenience init(
        workspace: Workspace,
        repository: Repository,
        now: Date
    ) {
        self.init(
            runs: (workspace.workflowRuns[repository.id] ?? [])
                .sorted { $0.createdAt > $1.createdAt }
                .map { ActionsRunRow(run: $0, now: now) },
            workflows: workspace.workflows[repository.id] ?? [],
            runnerState: workspace.runnerStates[repository.id]
                ?? .notInstalled,
            isPrivateRepository: repository.isPrivate,
            runnerEnabled: workspace.settings(for: repository.id)
                .runnerEnabled,
            autoPublish: workspace.settings(for: repository.id).autoPublish,
            requireWorkflowApproval: workspace.settings(for: repository.id)
                .requireWorkflowApproval,
            buildCommand: workspace.settings(for: repository.id)
                .buildCommand ?? "",
            testCommand: workspace.settings(for: repository.id)
                .testCommand ?? "",
            publishCommand: workspace.settings(for: repository.id)
                .publishCommand ?? ""
        )
    }

    public var runnerStatusText: String {
        if runnerState == .notInstalled, runnerEnabled, isPrivateRepository {
            return ActionsStrings.installingAutomatically
        }
        return ActionsStrings.text(for: runnerState)
    }
    public var showsStart: Bool { runnerState == .offline }
    public var showsRestart: Bool {
        switch runnerState {
        case .idle, .busy, .failed: true
        default: false
        }
    }

    public var verificationHeader: String {
        ActionsStrings.verificationHeader
    }
    public var buildCommandTitle: String { ActionsStrings.buildCommandTitle }
    public var testCommandTitle: String { ActionsStrings.testCommandTitle }
    public var publishCommandTitle: String {
        ActionsStrings.publishCommandTitle
    }
    public var publishCommandHint: String {
        ActionsStrings.publishCommandHint
    }
    public var commandPlaceholder: String { ActionsStrings.commandPlaceholder }
    public var detectTitle: String { ActionsStrings.detectTitle }
    public var openPullRequestTitle: String {
        ActionsStrings.openPullRequestTitle
    }
    public var workflowsHint: String { ActionsStrings.workflowsHint }
    public var installWorkflowsTitle: String {
        workflows.contains {
            $0.isManaged && [
                WorkflowTemplates.buildPath,
                WorkflowTemplates.testPath
            ].contains($0.path)
        }
            ? ActionsStrings.updateWorkflowsTitle
            : ActionsStrings.addWorkflowsTitle
    }

    public var runsHeader: String { ActionsStrings.runsHeader }
    public var emptyRunsTitle: String { ActionsStrings.emptyRunsTitle }
    public var workflowColumn: String { ActionsStrings.workflowColumn }
    public var roleColumn: String { ActionsStrings.roleColumn }
    public var referenceColumn: String { ActionsStrings.referenceColumn }
    public var statusColumn: String { ActionsStrings.statusColumn }
    public var startedColumn: String { ActionsStrings.startedColumn }
    public var runnerHeader: String { ActionsStrings.runnerHeader }
    public var runnerLabel: String { ActionsStrings.runnerLabel }
    public var runnerEnabledTitle: String {
        ActionsStrings.runnerEnabledTitle
    }
    public var publicRepositoryNote: String {
        ActionsStrings.publicRepositoryNote
    }
    public var startTitle: String { ActionsStrings.startTitle }
    public var restartTitle: String { ActionsStrings.restartTitle }
    public var optionsHeader: String { ActionsStrings.optionsHeader }
    public var autoPublishTitle: String { ActionsStrings.autoPublishTitle }
    public var workflowsHeader: String { ActionsStrings.workflowsHeader }
    public var managedLabel: String { ActionsStrings.managedLabel }
    public var requireApprovalTitle: String {
        ActionsStrings.requireApprovalTitle
    }

    public func refresh() async {}
    public func startRunner() async { runnerState = .idle }
    public func restartRunner() async { runnerState = .idle }
    public func detectCommands() async { detectCalls += 1 }
    public func installWorkflows() async { installWorkflowsCalls += 1 }
}
