import Foundation
import Observation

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
    /// Saved state that could not be read; nil once dismissed.
    var storageWarning: String? { get set }
    var hasAccount: Bool { get }
    var needsAttention: Bool { get }
    var isPaused: Bool { get }
    /// Offline or rate-limit line under the title; nil when online.
    var connectionText: String? { get }
    var commands: ShellCommands { get }

    var newIssueTitle: String { get }
    var pauseTitle: String { get }
    var inspectorTitle: String { get }
    var searchPrompt: String { get }
    var signInTitle: String { get }
    var signInMessage: String { get }
    var signInButtonTitle: String { get }
    var signInHelp: String { get }
    var errorTitle: String { get }
    var storageTitle: String { get }

    func title(for section: RepositorySection) -> String
    /// Questions on the board, active runs on agents; 0 hides the badge.
    func badge(for section: RepositorySection) -> Int
    /// ⌘1 to ⌘4; nil outside 1...4.
    func section(forShortcut number: Int) -> RepositorySection?
    func newIssue()
    func togglePause()
    func toggleInspector()
}

@Observable
public final class DefaultShellViewModel: ShellViewModel {
    public let board: DefaultBoardViewModel
    private let workspace: Workspace
    private let repository: Repository

    public var selection: RepositorySection? = .board
    public var isSearchPresented = false
    public var isSignInHelpShown = false
    public var errorMessage: String?

    public init(
        workspace: Workspace,
        repository: Repository,
        board: DefaultBoardViewModel
    ) {
        self.board = board
        self.workspace = workspace
        self.repository = repository
    }

    public var repositoryName: String { repository.name }
    public var repositoryID: String { repository.id }
    public var sections: [RepositorySection] { RepositorySection.allCases }
    public var storageWarning: String? {
        get { workspace.storageWarning }
        set { workspace.storageWarning = newValue }
    }
    public var hasAccount: Bool { workspace.account != nil }
    public var isPaused: Bool { workspace.isPaused }

    public var needsAttention: Bool {
        workspace.questions.contains { $0.repositoryID == repository.id }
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
            search: { [weak self] in self?.isSearchPresented = true },
            refresh: { [weak self] in
                Task { await self?.board.refresh() }
            }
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

    public var storageTitle: String {
        String(
            localized: "Shell.Storage.Title",
            defaultValue: "Some saved state could not be read"
        )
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
        case .coordinator, .settings:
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
    public var storageWarning: String?
    public var hasAccount = true
    public var needsAttention = false
    public var isPaused = false
    public var connectionText: String?
    public var badges: [RepositorySection: Int] = [:]

    public var commands: ShellCommands {
        ShellCommands(
            select: { _ in },
            newIssue: {},
            toggleInspector: {},
            togglePause: {},
            search: {},
            refresh: {}
        )
    }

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
    public let storageTitle = "Some saved state could not be read"

    public init(
        repositoryName: String = "Fieldnote",
        repositoryID: String = "northwind-labs/Fieldnote"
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
}
