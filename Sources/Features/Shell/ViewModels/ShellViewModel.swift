import Foundation
import Observation
import OSLog

@MainActor
public protocol ShellViewModel: AnyObject, Observable {
    associatedtype Board: BoardViewModel

    /// The window's board; search, inspector and new issue act on it.
    var board: Board { get }
    var repositoryName: String { get }
    var repositoryID: String { get }
    var sections: [RepositorySection] { get }
    var selection: RepositorySection? { get set }
    var isSearchPresented: Bool { get set }
    var isSignInHelpShown: Bool { get set }
    var errorMessage: String? { get set }
    var hasAccount: Bool { get }
    var needsAttention: Bool { get }
    var isPaused: Bool { get }
    var runnerFooter: RunnerFooter { get }
    /// "Restarting runner…" while a restart is under way, otherwise nil.
    var runnerProgressText: String? { get }
    /// Offline or rate-limit line under the title; nil when online.
    var connectionText: String? { get }
    var commands: ShellCommands { get }

    var footerTitle: String { get }
    var restartTitle: String { get }
    var newIssueTitle: String { get }
    var pauseTitle: String { get }
    var inspectorTitle: String { get }
    var searchPrompt: String { get }
    var signInTitle: String { get }
    var signInMessage: String { get }
    var signInButtonTitle: String { get }
    var signInHelp: String { get }
    var errorTitle: String { get }

    func title(for section: RepositorySection) -> String
    /// Questions on the board, active runs on agents; 0 hides the badge.
    func badge(for section: RepositorySection) -> Int
    /// ⌘1 to ⌘5; nil outside 1...5.
    func section(forShortcut number: Int) -> RepositorySection?
    func newIssue()
    func togglePause()
    func toggleInspector()
    func restartRunner() async
}

@Observable
public final class DefaultShellViewModel: ShellViewModel {
    public let board: DefaultBoardViewModel
    private let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "App",
        category: "ShellViewModel"
    )
    private let workspace: Workspace
    private let repository: Repository
    private let runner: any RunnerService
    private let statePollInterval: Duration
    private let statePollLimit: Int

    public private(set) var runnerProgressText: String?
    public var selection: RepositorySection? = .board
    public var isSearchPresented = false
    public var isSignInHelpShown = false
    public var errorMessage: String?

    public init(
        workspace: Workspace,
        repository: Repository,
        runner: any RunnerService,
        board: DefaultBoardViewModel,
        statePollInterval: Duration = .seconds(1),
        statePollLimit: Int = 30
    ) {
        self.statePollInterval = statePollInterval
        self.statePollLimit = statePollLimit
        self.board = board
        self.workspace = workspace
        self.repository = repository
        self.runner = runner
    }

    public var repositoryName: String { repository.name }
    public var repositoryID: String { repository.id }
    public var sections: [RepositorySection] { RepositorySection.allCases }
    public var hasAccount: Bool { workspace.account != nil }
    public var isPaused: Bool { workspace.isPaused }

    public var needsAttention: Bool {
        workspace.questions.contains { $0.repositoryID == repository.id }
    }

    public var runnerFooter: RunnerFooter {
        let state = workspace.runnerStates[repository.id] ?? .notInstalled
        switch state {
        case .idle, .busy:
            return RunnerFooter(
                text: String(
                    localized: "Shell.Runner.Online",
                    defaultValue: "Runner online"
                ),
                isOnline: true,
                canRestart: false
            )
        case .offline:
            return RunnerFooter(
                text: String(
                    localized: "Shell.Runner.Offline",
                    defaultValue: "Runner offline"
                ),
                isOnline: false,
                canRestart: true
            )
        case .failed:
            return RunnerFooter(
                text: String(
                    localized: "Shell.Runner.Failed",
                    defaultValue: "Runner failed"
                ),
                isOnline: false,
                canRestart: true
            )
        case .notInstalled:
            return RunnerFooter(
                text: String(
                    localized: "Shell.Runner.NotInstalled",
                    defaultValue: "Runner not installed"
                ),
                isOnline: false,
                canRestart: false
            )
        }
    }

    public var connectionText: String? {
        switch workspace.connection {
        case .online:
            return nil
        case .offline:
            return String(
                localized: "Shell.Connection.Offline",
                defaultValue: "Offline. Showing the last data; running agents continue."
            )
        case .rateLimited(let until):
            let time = until.formatted(date: .omitted, time: .shortened)
            return String(
                localized: "Shell.Connection.RateLimited",
                defaultValue: "GitHub rate limit reached. Resumes at \(time)."
            )
        }
    }

    public var commands: ShellCommands {
        ShellCommands(
            select: { [weak self] in self?.selection = $0 },
            newIssue: { [weak self] in self?.newIssue() },
            toggleInspector: { [weak self] in self?.toggleInspector() },
            togglePause: { [weak self] in self?.togglePause() },
            moveToTodo: backlogSelection.map { number in
                { [weak self] in self?.board.moveToTodo(number) }
            },
            search: { [weak self] in self?.isSearchPresented = true }
        )
    }

    /// The selected issue, when it is in Backlog on the board.
    private var backlogSelection: Int? {
        guard
            selection == .board,
            let number = board.selectedIssueNumber,
            workspace.issues[repository.id]?.first(
                where: { $0.number == number }
            )?.status == .backlog
        else { return nil }
        return number
    }

    public var footerTitle: String {
        String(localized: "Shell.Footer.Title", defaultValue: "This Mac")
    }
    public var restartTitle: String {
        String(localized: "Shell.Footer.Restart", defaultValue: "Restart")
    }
    public var newIssueTitle: String {
        String(localized: "Shell.Toolbar.NewIssue", defaultValue: "New issue")
    }
    public var pauseTitle: String {
        isPaused
            ? String(
                localized: "Shell.Toolbar.ResumeAgents",
                defaultValue: "Resume agents"
            )
            : String(
                localized: "Shell.Toolbar.PauseAgents",
                defaultValue: "Pause agents"
            )
    }
    public var inspectorTitle: String {
        String(
            localized: "Shell.Toolbar.Inspector",
            defaultValue: "Toggle inspector"
        )
    }
    public var searchPrompt: String {
        String(localized: "Shell.Search.Prompt", defaultValue: "Search issues")
    }
    public var signInTitle: String {
        String(
            localized: "Shell.SignIn.Title",
            defaultValue: "Sign in to GitHub"
        )
    }
    public var signInMessage: String {
        String(
            localized: "Shell.SignIn.Message",
            defaultValue: "Project Manager uses your GitHub CLI login."
        )
    }
    public var signInButtonTitle: String {
        String(
            localized: "Shell.SignIn.Button",
            defaultValue: "How to sign in"
        )
    }
    public var signInHelp: String {
        String(
            localized: "Shell.SignIn.Help",
            defaultValue: "Run “gh auth login” in Terminal, then reopen Project Manager."
        )
    }
    public var errorTitle: String {
        String(localized: "Shell.Error.Title", defaultValue: "Something failed")
    }

    public func title(for section: RepositorySection) -> String {
        section.title
    }

    public func badge(for section: RepositorySection) -> Int {
        switch section {
        case .board:
            workspace.questions.filter { $0.repositoryID == repository.id }
                .count
        case .agents:
            workspace.activeRuns(in: repository.id).count
        case .actions, .coordinator, .settings:
            0
        }
    }

    public func section(forShortcut number: Int) -> RepositorySection? {
        let all = RepositorySection.allCases
        guard (1...all.count).contains(number) else { return nil }
        return all[number - 1]
    }

    public func newIssue() {
        selection = .board
        board.beginNewIssue(in: .backlog)
    }

    public func togglePause() {
        workspace.isPaused.toggle()
    }

    public func toggleInspector() {
        board.isInspectorPresented.toggle()
    }

    public func restartRunner() async {
        runnerProgressText = String(
            localized: "Shell.Runner.Restarting",
            defaultValue: "Restarting runner…"
        )
        defer { runnerProgressText = nil }
        do {
            try await runner.restart(for: repository)
        } catch {
            logger.error(
                "Runner restart failed: \(error.localizedDescription)"
            )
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
}

@Observable
public final class MockShellViewModel: ShellViewModel {
    public let board = MockBoardViewModel()
    public var repositoryName: String
    public var repositoryID: String
    public var sections = RepositorySection.allCases
    public var selection: RepositorySection? = .board
    public var isSearchPresented = false
    public var isSignInHelpShown = false
    public var errorMessage: String?
    public var hasAccount = true
    public var needsAttention = false
    public var isPaused = false
    public var runnerFooter = RunnerFooter(
        text: "Runner online",
        isOnline: true,
        canRestart: false
    )
    public var runnerProgressText: String?
    public var connectionText: String?
    public var badges: [RepositorySection: Int] = [:]
    public private(set) var restartCount = 0

    public var commands: ShellCommands {
        ShellCommands(
            select: { _ in },
            newIssue: {},
            toggleInspector: {},
            togglePause: {},
            search: {}
        )
    }

    public let footerTitle = "This Mac"
    public let restartTitle = "Restart"
    public let newIssueTitle = "New issue"
    public var pauseTitle: String {
        isPaused ? "Resume agents" : "Pause agents"
    }
    public let inspectorTitle = "Toggle inspector"
    public let searchPrompt = "Search issues"
    public let signInTitle = "Sign in to GitHub"
    public let signInMessage = "Project Manager uses your GitHub CLI login."
    public let signInButtonTitle = "How to sign in"
    public let signInHelp = "Run “gh auth login” in Terminal."
    public let errorTitle = "Something failed"

    public init(
        repositoryName: String = "TabBook",
        repositoryID: String = "terwanerik/TabBook"
    ) {
        self.repositoryName = repositoryName
        self.repositoryID = repositoryID
    }

    public func title(for section: RepositorySection) -> String {
        section.rawValue.capitalized
    }

    public func badge(for section: RepositorySection) -> Int {
        badges[section] ?? 0
    }

    public func section(forShortcut number: Int) -> RepositorySection? {
        let all = RepositorySection.allCases
        guard (1...all.count).contains(number) else { return nil }
        return all[number - 1]
    }

    public func newIssue() { board.isNewIssuePresented = true }
    public func togglePause() { isPaused.toggle() }
    public func toggleInspector() { board.isInspectorPresented.toggle() }
    public func restartRunner() async { restartCount += 1 }
}
