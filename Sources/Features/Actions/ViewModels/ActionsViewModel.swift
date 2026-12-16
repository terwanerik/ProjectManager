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
    var showsInstall: Bool { get }
    var showsStart: Bool { get }
    var showsRestart: Bool { get }
    var isWorking: Bool { get }
    var autoPublish: Bool { get set }
    var requireWorkflowApproval: Bool { get set }
    var errorMessage: String? { get set }

    var runsHeader: String { get }
    var emptyRunsTitle: String { get }
    var workflowColumn: String { get }
    var roleColumn: String { get }
    var referenceColumn: String { get }
    var statusColumn: String { get }
    var startedColumn: String { get }
    var runnerHeader: String { get }
    var runnerLabel: String { get }
    var installTitle: String { get }
    var startTitle: String { get }
    var restartTitle: String { get }
    var optionsHeader: String { get }
    var autoPublishTitle: String { get }
    var requireApprovalTitle: String { get }
    var workflowsHeader: String { get }
    var managedLabel: String { get }

    func refresh() async
    func installRunner() async
    func startRunner() async
    func restartRunner() async
}

@Observable
public final class DefaultActionsViewModel: ActionsViewModel {
    private let workspace: Workspace
    private let repository: Repository
    private let actions: any ActionsService
    private let runner: any RunnerService
    private let settingsStore: any SettingsStore
    private let now: () -> Date

    /// The last save started by a toggle; tests await it.
    @ObservationIgnored
    public private(set) var pendingSave: Task<Void, Never>?

    public var isWorking = false
    public var errorMessage: String?

    public init(
        workspace: Workspace,
        repository: Repository,
        actions: any ActionsService,
        runner: any RunnerService,
        settingsStore: any SettingsStore,
        now: @escaping () -> Date = { Date() }
    ) {
        self.workspace = workspace
        self.repository = repository
        self.actions = actions
        self.runner = runner
        self.settingsStore = settingsStore
        self.now = now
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
        ActionsStrings.text(for: runnerState)
    }

    public var showsInstall: Bool { runnerState == .notInstalled }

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

    public var runsHeader: String { ActionsStrings.runsHeader }
    public var emptyRunsTitle: String { ActionsStrings.emptyRunsTitle }
    public var workflowColumn: String { ActionsStrings.workflowColumn }
    public var roleColumn: String { ActionsStrings.roleColumn }
    public var referenceColumn: String { ActionsStrings.referenceColumn }
    public var statusColumn: String { ActionsStrings.statusColumn }
    public var startedColumn: String { ActionsStrings.startedColumn }
    public var runnerHeader: String { ActionsStrings.runnerHeader }
    public var runnerLabel: String { ActionsStrings.runnerLabel }
    public var installTitle: String { ActionsStrings.installTitle }
    public var startTitle: String { ActionsStrings.startTitle }
    public var restartTitle: String { ActionsStrings.restartTitle }
    public var optionsHeader: String { ActionsStrings.optionsHeader }
    public var autoPublishTitle: String { ActionsStrings.autoPublishTitle }
    public var workflowsHeader: String { ActionsStrings.workflowsHeader }
    public var managedLabel: String { ActionsStrings.managedLabel }
    public var requireApprovalTitle: String {
        ActionsStrings.requireApprovalTitle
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

    public func installRunner() async { await perform(.install) }
    public func startRunner() async { await perform(.start) }
    public func restartRunner() async { await perform(.restart) }

    private enum RunnerAction {
        case install, start, restart
    }

    private func perform(_ action: RunnerAction) async {
        isWorking = true
        defer { isWorking = false }
        do {
            switch action {
            case .install: try await runner.install(for: repository)
            case .start: try await runner.start(for: repository)
            case .restart: try await runner.restart(for: repository)
            }
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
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
    public var isWorking = false
    public var autoPublish: Bool
    public var requireWorkflowApproval: Bool
    public var errorMessage: String?

    public init(
        runs: [ActionsRunRow] = [],
        workflows: [WorkflowFile] = [],
        runnerState: RunnerState = .notInstalled,
        autoPublish: Bool = false,
        requireWorkflowApproval: Bool = true,
        errorMessage: String? = nil
    ) {
        self.runs = runs
        self.workflows = workflows
        self.runnerState = runnerState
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
            autoPublish: workspace.settings(for: repository.id).autoPublish,
            requireWorkflowApproval: workspace.settings(for: repository.id)
                .requireWorkflowApproval
        )
    }

    public var runnerStatusText: String {
        ActionsStrings.text(for: runnerState)
    }
    public var showsInstall: Bool { runnerState == .notInstalled }
    public var showsStart: Bool { runnerState == .offline }
    public var showsRestart: Bool {
        switch runnerState {
        case .idle, .busy, .failed: true
        default: false
        }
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
    public var installTitle: String { ActionsStrings.installTitle }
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
    public func installRunner() async { runnerState = .offline }
    public func startRunner() async { runnerState = .idle }
    public func restartRunner() async { runnerState = .idle }
}
