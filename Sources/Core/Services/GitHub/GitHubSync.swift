import Foundation
import OSLog

/// Pulls GitHub into the `Workspace`. GitHub is the truth; running agents
/// and their logs are never touched.
@MainActor
public final class GitHubSync {
    private let workspace: Workspace
    private let github: any GitHubService
    private let collaboratorInterval: TimeInterval
    private var etags: [String: String] = [:]
    private var collaboratorsFetchedAt: [String: Date] = [:]
    private var collaboratorLists: [String: [String]] = [:]
    private var tasks: [String: Task<Void, Never>] = [:]
    private let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "App",
        category: "GitHubSync"
    )

    public init(
        workspace: Workspace,
        github: any GitHubService,
        collaboratorInterval: TimeInterval = 3600
    ) {
        self.workspace = workspace
        self.github = github
        self.collaboratorInterval = collaboratorInterval
    }

    /// The collaborators last fetched for a repository.
    public func collaborators(for repositoryID: String) -> [String] {
        collaboratorLists[repositoryID] ?? []
    }

    public func refresh(_ repository: Repository) async {
        do {
            try await refreshIssues(repository)
            workspace.pullRequests[repository.id] = try await github
                .pullRequests(in: repository)
            try await refreshCollaborators(repository)
            workspace.connection = .online
        } catch {
            apply(error)
        }
    }

    /// Starts one polling loop per tracked repository. Safe to call again.
    public func start() {
        for repository in workspace.repositories
        where tasks[repository.id] == nil {
            tasks[repository.id] = Task { [weak self] in
                while !Task.isCancelled {
                    guard let self else { return }
                    await self.refresh(repository)
                    let delay = self.delay(for: repository)
                    do {
                        try await Task.sleep(for: .seconds(delay))
                    } catch {
                        return
                    }
                }
            }
        }
        if workspace.account == nil {
            Task { await refreshAccount() }
        }
    }

    public func stop() {
        tasks.values.forEach { $0.cancel() }
        tasks = [:]
    }

    // MARK: Private

    private func refreshAccount() async {
        do {
            workspace.account = try await github.currentUser()
        } catch {
            logger.error("Account failed: \(error.localizedDescription)")
        }
    }

    private func refreshIssues(
        _ repository: Repository
    ) async throws(GitHubError) {
        let id = repository.id
        let page = try await github.issues(in: repository, etag: etags[id])
        guard let issues = page.issues else { return }
        let previous = Dictionary(
            (workspace.issues[id] ?? []).map { ($0.number, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        // Commit issues and the etag only after every comment fetch worked,
        // so a failed poll is retried in full.
        var fetched: [Int: [Comment]] = [:]
        for issue in issues
        where previous[issue.number]?.updatedAt != issue.updatedAt {
            fetched[issue.number] = try await github.comments(
                on: issue.number,
                in: repository
            )
        }
        workspace.issues[id] = issues
        for (number, comments) in fetched {
            workspace.comments[id, default: [:]][number] = comments
        }
        etags[id] = page.etag
        workspace.syncedRepositories.insert(id)
    }

    private func refreshCollaborators(
        _ repository: Repository
    ) async throws(GitHubError) {
        let id = repository.id
        if let last = collaboratorsFetchedAt[id],
            Date().timeIntervalSince(last) < collaboratorInterval
        {
            return
        }
        collaboratorLists[id] = try await github.collaborators(in: repository)
        collaboratorsFetchedAt[id] = Date()
    }

    private func apply(_ error: any Error) {
        logger.error("Refresh failed: \(error.localizedDescription)")
        switch error as? GitHubError {
        case .offline:
            workspace.connection = .offline
        case .rateLimited(let until):
            workspace.connection = .rateLimited(until: until)
        default:
            break
        }
    }

    /// Poll interval, or until the rate limit resets if that is later.
    private func delay(for repository: Repository) -> TimeInterval {
        let interval = TimeInterval(
            workspace.settings(for: repository.id).pollInterval
        )
        if case .rateLimited(let until) = workspace.connection {
            return max(interval, until.timeIntervalSinceNow)
        }
        return interval
    }
}
