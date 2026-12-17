import Foundation
import Observation
import OSLog

@MainActor
public protocol RepositoriesViewModel: AnyObject, Observable {
    associatedtype SettingsModel: AppSettingsViewModel

    var selection: HomeSection? { get set }
    var text: RepositoriesText { get }
    var errorMessage: String? { get set }
    var subtitle: String { get }
    var rows: [RepositoryRowContent] { get }
    var isFolderPickerPresented: Bool { get set }
    var isAddingFolder: Bool { get }
    var repositoryPendingRemoval: Repository? { get set }
    var isConfirmingRemoval: Bool { get set }
    var removalTitle: String { get }

    /// The app settings shown by the sidebar's settings sections.
    func makeAppSettingsViewModel() -> SettingsModel
    func chooseFolder()
    /// Links the git folder to its GitHub repository and tracks it. Returns
    /// the repository, so the caller can open its window.
    func addFolder(_ url: URL) async -> Repository?
    func folderPickerFailed(_ error: any Error)
    func requestRemoval(of repository: Repository)
    /// Stops tracking the pending repository. Nothing on disk or on GitHub
    /// is touched.
    func confirmRemoval() async
}

@Observable
public final class DefaultRepositoriesViewModel: RepositoriesViewModel {
    public let text = RepositoriesText()
    public var selection: HomeSection? = .repositories
    public var errorMessage: String?
    public var isFolderPickerPresented = false
    public private(set) var isAddingFolder = false
    public var repositoryPendingRemoval: Repository?
    public var isConfirmingRemoval = false

    private let workspace: Workspace
    private let settingsStore: any SettingsStore
    private let github: any GitHubService
    private let localRepositories: any LocalRepositoryService
    private let runner: any RunnerService
    private let coordinator: any CoordinatorService
    private let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "App",
        category: "RepositoriesViewModel"
    )

    public init(
        workspace: Workspace,
        settingsStore: any SettingsStore,
        github: any GitHubService,
        localRepositories: any LocalRepositoryService,
        runner: any RunnerService,
        coordinator: any CoordinatorService
    ) {
        self.workspace = workspace
        self.settingsStore = settingsStore
        self.github = github
        self.localRepositories = localRepositories
        self.runner = runner
        self.coordinator = coordinator
    }

    public func makeAppSettingsViewModel() -> DefaultAppSettingsViewModel {
        DefaultAppSettingsViewModel(
            workspace: workspace,
            settingsStore: settingsStore,
            coordinator: coordinator
        )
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
                runner: runnerText(workspace.runnerStates[repository.id]),
                isLoading: !workspace.syncedRepositories
                    .contains(repository.id) && issues.isEmpty
            )
        }
    }

    public func chooseFolder() {
        isFolderPickerPresented = true
    }

    public func folderPickerFailed(_ error: any Error) {
        logger.error("Folder picker failed: \(error.localizedDescription)")
        errorMessage = error.localizedDescription
    }

    public func addFolder(_ url: URL) async -> Repository? {
        isAddingFolder = true
        defer { isAddingFolder = false }
        let local: LocalRepository
        do {
            local = try await localRepositories.inspect(url)
        } catch {
            logger.error("Inspect failed: \(error.localizedDescription)")
            errorMessage = error.localizedDescription
            return nil
        }
        let path = local.root.path
        let tracked = workspace.repositories.first {
            $0.id.lowercased() == local.gitHubID.lowercased()
        }
        let repository: Repository
        if let tracked {
            repository = tracked
        } else {
            do {
                repository = try await github.repository(local.gitHubID)
            } catch {
                logger.error("GitHub failed: \(error.localizedDescription)")
                errorMessage = error.localizedDescription
                return nil
            }
        }
        var settings = workspace.settings
        if let index = settings.repositories.firstIndex(where: {
            $0.repositoryID == repository.id
        }) {
            settings.repositories[index].localPath = path
        } else {
            var added = RepositorySettings.defaults(for: repository.id)
            added.localPath = path
            settings.repositories.append(added)
        }
        do {
            try await settingsStore.save(settings)
        } catch {
            logger.error("Add failed: \(error.localizedDescription)")
            errorMessage = error.localizedDescription
            return nil
        }
        workspace.settings = settings
        if tracked == nil { workspace.repositories.append(repository) }
        return repository
    }

    public var removalTitle: String {
        repositoryPendingRemoval.map(text.removeTitle(for:)) ?? ""
    }

    public func requestRemoval(of repository: Repository) {
        repositoryPendingRemoval = repository
        isConfirmingRemoval = true
    }

    public func confirmRemoval() async {
        defer {
            repositoryPendingRemoval = nil
            isConfirmingRemoval = false
        }
        guard let repository = repositoryPendingRemoval else { return }
        var settings = workspace.settings
        settings.repositories.removeAll { $0.repositoryID == repository.id }
        do {
            try await settingsStore.save(settings)
        } catch {
            logger.error("Remove failed: \(error.localizedDescription)")
            errorMessage = error.localizedDescription
            return
        }
        workspace.settings = settings
        workspace.repositories.removeAll { $0.id == repository.id }
        let id = repository.id
        workspace.issues[id] = nil
        workspace.pullRequests[id] = nil
        workspace.comments[id] = nil
        workspace.workflowRuns[id] = nil
        workspace.workflows[id] = nil
        workspace.runnerStates[id] = nil
        workspace.coordinator[id] = nil
        workspace.history[id] = nil
        workspace.syncErrors[id] = nil
        workspace.syncedRepositories.remove(id)
        workspace.questions.removeAll { $0.repositoryID == id }
        await runner.stop(for: repository)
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
    public var selection: HomeSection? = .repositories
    public var errorMessage: String?
    public var subtitle: String
    public var rows: [RepositoryRowContent]
    public var isFolderPickerPresented = false
    public var isAddingFolder: Bool
    public var repositoryPendingRemoval: Repository?
    public var isConfirmingRemoval = false
    public var removalTitle = ""

    public init(
        subtitle: String = "",
        rows: [RepositoryRowContent] = [],
        isAddingFolder: Bool = false
    ) {
        self.subtitle = subtitle
        self.rows = rows
        self.isAddingFolder = isAddingFolder
    }

    public func makeAppSettingsViewModel() -> MockAppSettingsViewModel {
        MockAppSettingsViewModel()
    }
    public func chooseFolder() { isFolderPickerPresented = true }
    public func addFolder(_ url: URL) async -> Repository? { nil }
    public func folderPickerFailed(_ error: any Error) {}
    public func requestRemoval(of repository: Repository) {
        repositoryPendingRemoval = repository
        isConfirmingRemoval = true
    }
    public func confirmRemoval() async {}
}
