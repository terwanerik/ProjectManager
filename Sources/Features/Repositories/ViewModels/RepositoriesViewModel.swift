import Foundation
import Observation
import OSLog

@MainActor
public protocol RepositoriesViewModel: AnyObject, Observable {
    var text: RepositoriesText { get }
    var errorMessage: String? { get set }
    var subtitle: String { get }
    var rows: [RepositoryRowContent] { get }
    var available: [AvailableRepositoryContent] { get }

    /// Tracks the repository with default settings. True when added; the
    /// caller then opens its window.
    func add(_ repository: Repository) async -> Bool
}

@Observable
public final class DefaultRepositoriesViewModel: RepositoriesViewModel {
    public let text = RepositoriesText()
    public var errorMessage: String?

    private let workspace: Workspace
    private let settingsStore: any SettingsStore
    private let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "App",
        category: "RepositoriesViewModel"
    )

    public init(
        workspace: Workspace,
        settingsStore: any SettingsStore
    ) {
        self.workspace = workspace
        self.settingsStore = settingsStore
    }

    public var subtitle: String {
        let count = workspace.repositories.count
        guard let account = workspace.account else {
            return String(
                localized: "Repositories.Header.SubtitleSignedOut",
                defaultValue: "\(count) tracked · not signed in"
            )
        }
        return String(
            localized: "Repositories.Header.Subtitle",
            defaultValue: "\(count) tracked · signed in as \(account)"
        )
    }

    public var rows: [RepositoryRowContent] {
        workspace.repositories.map { repository in
            let issues = workspace.issues[repository.id] ?? []
            return RepositoryRowContent(
                repository: repository,
                openIssues: issues.filter { !$0.status.isClosed }.count,
                runningAgents: workspace.activeRuns(in: repository.id).count,
                questions: workspace.questions
                    .filter { $0.repositoryID == repository.id }.count,
                runner: runnerText(workspace.runnerStates[repository.id])
            )
        }
    }

    public var available: [AvailableRepositoryContent] {
        workspace.available.map { repository in
            AvailableRepositoryContent(
                repository: repository,
                visibility: repository.isPrivate ? privateText : publicText
            )
        }
    }

    public func add(_ repository: Repository) async -> Bool {
        guard !workspace.repositories.contains(where: {
            $0.id == repository.id
        }) else { return false }
        var settings = workspace.settings
        if !settings.repositories.contains(where: {
            $0.repositoryID == repository.id
        }) {
            settings.repositories.append(.defaults(for: repository.id))
        }
        do {
            try await settingsStore.save(settings)
        } catch {
            logger.error("Add failed: \(error.localizedDescription)")
            errorMessage = error.localizedDescription
            return false
        }
        workspace.settings = settings
        workspace.repositories.append(repository)
        workspace.available.removeAll { $0.id == repository.id }
        return true
    }

    private var privateText: String {
        String(
            localized: "Repositories.Add.Private",
            defaultValue: "Private"
        )
    }

    private var publicText: String {
        String(
            localized: "Repositories.Add.Public",
            defaultValue: "Public"
        )
    }

    private func runnerText(_ state: RunnerState?) -> String {
        switch state ?? .notInstalled {
        case .notInstalled:
            String(
                localized: "Repositories.Runner.NotInstalled",
                defaultValue: "Not installed"
            )
        case .offline:
            String(
                localized: "Repositories.Runner.Offline",
                defaultValue: "Offline"
            )
        case .idle:
            String(
                localized: "Repositories.Runner.Idle",
                defaultValue: "Idle"
            )
        case .busy:
            String(
                localized: "Repositories.Runner.Busy",
                defaultValue: "Busy"
            )
        case .failed:
            String(
                localized: "Repositories.Runner.Failed",
                defaultValue: "Failed"
            )
        }
    }
}

/// Fixed content for previews.
@Observable
public final class MockRepositoriesViewModel: RepositoriesViewModel {
    public var text = RepositoriesText()
    public var errorMessage: String?
    public var subtitle: String
    public var rows: [RepositoryRowContent]
    public var available: [AvailableRepositoryContent]

    public init(
        subtitle: String = "",
        rows: [RepositoryRowContent] = [],
        available: [AvailableRepositoryContent] = []
    ) {
        self.subtitle = subtitle
        self.rows = rows
        self.available = available
    }

    public func add(_ repository: Repository) async -> Bool { true }
}
