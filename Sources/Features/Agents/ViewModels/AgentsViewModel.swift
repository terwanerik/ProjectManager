import Foundation
import Observation
import OSLog

@MainActor
public protocol AgentsViewModel: AnyObject, Observable {
    var sections: [AgentsSection] { get }
    var selectedRunID: UUID? { get set }
    var selectedRow: AgentRowModel? { get }
    /// The worktree path of the selected run, with `~` for home.
    var selectedPath: String? { get }
    var logLines: [LogLineModel] { get }
    var canStop: Bool { get }
    var canDiscard: Bool { get }
    var isDiscardConfirmationShown: Bool { get set }
    var isErrorShown: Bool { get set }
    var errorMessage: String? { get set }

    var emptyTitle: String { get }
    var emptyMessage: String { get }
    var noSelectionTitle: String { get }
    var noLogTitle: String { get }
    var stopTitle: String { get }
    var discardTitle: String { get }
    var discardConfirmTitle: String { get }
    var discardConfirmMessage: String { get }
    var cancelTitle: String { get }
    var errorTitle: String { get }
    var dismissTitle: String { get }

    /// Shows the selected run's log and follows it while the run is active.
    /// Cancelled by the view when the selection changes.
    func loadLog() async
    func stop() async
    /// Stops one run, active or queued. Other runs are left alone.
    func stop(runID: UUID) async
    func requestDiscard()
    func discard() async
}

extension AgentsViewModel {
    public var emptyTitle: String {
        String(
            localized: "Agents.Empty.Title",
            defaultValue: "No agents yet"
        )
    }

    public var emptyMessage: String {
        String(
            localized: "Agents.Empty.Message",
            defaultValue: "Agents show up here when they start on an issue."
        )
    }

    public var noSelectionTitle: String {
        String(
            localized: "Agents.Log.NoSelection",
            defaultValue: "Select an agent to see its log"
        )
    }

    public var noLogTitle: String {
        String(
            localized: "Agents.Log.Empty",
            defaultValue: "Nothing logged yet"
        )
    }

    public var stopTitle: String {
        String(localized: "Agents.Log.Stop", defaultValue: "Stop")
    }

    public var discardTitle: String {
        String(
            localized: "Agents.Log.Discard",
            defaultValue: "Discard worktree"
        )
    }

    public var discardConfirmTitle: String {
        String(
            localized: "Agents.Discard.ConfirmTitle",
            defaultValue: "Discard this worktree?"
        )
    }

    public var discardConfirmMessage: String {
        String(
            localized: "Agents.Discard.ConfirmMessage",
            defaultValue: "Work that is not pushed is lost for good."
        )
    }

    public var cancelTitle: String {
        String(localized: "Agents.Discard.Cancel", defaultValue: "Cancel")
    }

    public var errorTitle: String {
        String(
            localized: "Agents.Error.Title",
            defaultValue: "Something went wrong"
        )
    }

    public var dismissTitle: String {
        String(localized: "Agents.Error.Dismiss", defaultValue: "OK")
    }

    public var canStop: Bool { selectedRow?.state.isActive ?? false }
}

// MARK: - Default

@Observable
public final class DefaultAgentsViewModel: AgentsViewModel {
    public var selectedRunID: UUID?
    public var isDiscardConfirmationShown = false
    public var errorMessage: String?
    public private(set) var hasUnpushedWork = false

    private let workspace: Workspace
    private let repository: Repository
    private let runner: any AgentRunner
    private let worktrees: any WorktreeService
    private let logStore: any LogStore
    private let paths: AppPaths
    private let now: () -> Date
    private let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "App",
        category: "AgentsViewModel"
    )

    public init(
        workspace: Workspace,
        repository: Repository,
        runner: any AgentRunner,
        worktrees: any WorktreeService,
        logStore: any LogStore,
        paths: AppPaths = .standard,
        now: @escaping () -> Date = Date.init
    ) {
        self.workspace = workspace
        self.repository = repository
        self.runner = runner
        self.worktrees = worktrees
        self.logStore = logStore
        self.paths = paths
        self.now = now
    }

    public var sections: [AgentsSection] {
        AgentsPresentation.sections(
            runs: runs,
            frozenNow: nil
        )
    }

    public var selectedRow: AgentRowModel? {
        selectedRun.map { AgentsPresentation.row($0, frozenNow: nil) }
    }

    public var selectedPath: String? {
        selectedRun.flatMap(worktreeURL(for:)).map {
            $0.path.replacingOccurrences(
                of: NSHomeDirectory(),
                with: "~"
            )
        }
    }

    public var logLines: [LogLineModel] {
        guard let run = selectedRun else { return [] }
        return (workspace.logs[run.sessionID] ?? [])
            .map(AgentsPresentation.line)
    }

    public var canDiscard: Bool {
        guard let run = selectedRun else { return false }
        return AgentsPresentation.canDiscard(run) && hasUnpushedWork
    }

    public var isErrorShown: Bool {
        get { errorMessage != nil }
        set { if !newValue { errorMessage = nil } }
    }

    public func loadLog() async {
        hasUnpushedWork = false
        guard let run = selectedRun, let worktree = worktreeURL(for: run) else {
            return
        }
        if AgentsPresentation.canDiscard(run), run.worktreePath != nil {
            do {
                hasUnpushedWork = try await worktrees.hasUnpushedWork(
                    at: worktree
                )
            } catch {
                logger.error(
                    "Unpushed check failed: \(error.localizedDescription)"
                )
            }
        }
        if run.state.isActive || run.state == .needsInput {
            for await entries in await logStore.follow(
                sessionID: run.sessionID,
                worktree: worktree
            ) {
                store(entries, for: run.sessionID)
            }
        } else {
            store(
                await logStore.entries(
                    sessionID: run.sessionID,
                    worktree: worktree
                ),
                for: run.sessionID
            )
        }
    }

    public func stop() async {
        guard let id = selectedRunID else { return }
        await stop(runID: id)
    }

    public func stop(runID: UUID) async {
        guard runs.first(where: { $0.id == runID })?.state.isActive == true
        else { return }
        // Mark it first: the driver keeps `.stopped` when the run ends and
        // saves it, so the process exit is not recorded as a failure.
        workspace.markStoppedByUser(runID, at: now())
        await runner.stop(runID: runID)
    }

    public func requestDiscard() {
        guard canDiscard else { return }
        isDiscardConfirmationShown = true
    }

    public func discard() async {
        isDiscardConfirmationShown = false
        guard let run = selectedRun, let worktree = worktreeURL(for: run) else {
            return
        }
        do {
            try await worktrees.remove(at: worktree, discardingWork: true)
            update(run.id) { $0.worktreePath = nil }
            hasUnpushedWork = false
        } catch {
            logger.error("Discard failed: \(error.localizedDescription)")
            errorMessage = error.localizedDescription
        }
    }

    // MARK: Helpers

    private var runs: [AgentRun] {
        workspace.runs.filter { $0.repositoryID == repository.id }
    }

    private var selectedRun: AgentRun? {
        runs.first { $0.id == selectedRunID }
    }

    private func worktreeURL(for run: AgentRun) -> URL? {
        if let path = run.worktreePath { return URL(filePath: path) }
        return run.issueNumber.map {
            paths.worktree(for: run.repositoryID, issue: $0)
        }
    }

    /// Keeps what is shown when the file has nothing yet.
    private func store(_ entries: [LogEntry], for sessionID: UUID) {
        guard !entries.isEmpty else { return }
        workspace.logs[sessionID] = entries
    }

    private func update(_ id: UUID, _ change: (inout AgentRun) -> Void) {
        guard let index = workspace.runs.firstIndex(where: { $0.id == id })
        else { return }
        change(&workspace.runs[index])
    }
}

// MARK: - Mock

@Observable
public final class MockAgentsViewModel: AgentsViewModel {
    public var sections: [AgentsSection]
    public var selectedRunID: UUID? {
        didSet { refreshSelection() }
    }
    public var selectedRow: AgentRowModel?
    public var selectedPath: String?
    public var logLines: [LogLineModel] = []
    public var canDiscard: Bool
    public var isDiscardConfirmationShown = false
    public var errorMessage: String?
    public private(set) var calls: [String] = []

    private let runs: [AgentRun]
    private let logs: [UUID: [LogEntry]]
    private let frozenNow: Date?

    public init(
        workspace: Workspace,
        repository: Repository,
        selectedRunID: UUID? = nil,
        canDiscard: Bool = false,
        frozenNow: Date? = DemoData.now
    ) {
        let runs = workspace.runs.filter { $0.repositoryID == repository.id }
        self.runs = runs
        self.logs = workspace.logs
        self.frozenNow = frozenNow
        self.sections = AgentsPresentation.sections(
            runs: runs,
            frozenNow: frozenNow
        )
        self.selectedRunID = selectedRunID
        self.canDiscard = canDiscard
        refreshSelection()
    }

    public var isErrorShown: Bool {
        get { errorMessage != nil }
        set { if !newValue { errorMessage = nil } }
    }

    public func loadLog() async { calls.append("loadLog") }
    public func stop() async { calls.append("stop") }
    public func stop(runID: UUID) async { calls.append("stop \(runID)") }
    public func requestDiscard() { isDiscardConfirmationShown = true }
    public func discard() async { calls.append("discard") }

    private func refreshSelection() {
        let run = runs.first { $0.id == selectedRunID }
        selectedRow = run.map {
            AgentsPresentation.row($0, frozenNow: frozenNow)
        }
        selectedPath = run?.worktreePath.map {
            $0.replacingOccurrences(of: NSHomeDirectory(), with: "~")
        }
        logLines = run.map {
            (logs[$0.sessionID] ?? []).map(AgentsPresentation.line)
        } ?? []
    }
}
