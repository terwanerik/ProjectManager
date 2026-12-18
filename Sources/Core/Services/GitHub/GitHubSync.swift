import Foundation
import OSLog

/// Pulls GitHub into the `Workspace`. GitHub is the truth; running agents
/// and their logs are never touched.
@MainActor
public final class GitHubSync: IssueSyncService {
    private let workspace: Workspace
    private let github: any GitHubService
    private let collaboratorInterval: TimeInterval
    private var etags: [String: String] = [:]
    private var collaboratorsFetchedAt: [String: Date] = [:]
    private var collaboratorLists: [String: [String]] = [:]
    /// `updatedAt` of each issue when its comments last loaded fully.
    private var commentsFetchedFor: [String: [Int: Date]] = [:]
    private var tasks: [String: Task<Void, Never>] = [:]
    /// The running refresh of each repository, so none overlap.
    private var inFlight: [String: Task<Void, Never>] = [:]
    private var isLoadingAccount = false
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

    /// Loads a repository that startup could not, keeping its position.
    /// Returns the placeholder if GitHub still fails.
    public func resolvePlaceholder(
        _ repository: Repository
    ) async -> Repository {
        do {
            let loaded = try await github.repository(repository.id)
            workspace.repositories = workspace.repositories.map {
                $0.id == repository.id ? loaded : $0
            }
            return loaded
        } catch {
            logger.error("Repository failed: \(error.localizedDescription)")
            return repository
        }
    }

    public func refresh(_ repository: Repository) async {
        await refresh(repository, force: false)
    }

    /// An unforced call joins a running refresh. A forced one waits for it,
    /// then syncs again without the cached ETag.
    public func refresh(_ repository: Repository, force: Bool) async {
        let id = repository.id
        while let running = inFlight[id] {
            await running.value
            if !force { return }
        }
        // The task clears its own slot, so waiters never see it finished.
        let task = Task {
            await self.sync(repository, force: force)
            self.inFlight[id] = nil
        }
        inFlight[id] = task
        await task.value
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
        Task { await refreshAccountIfNeeded() }
    }

    public func stop() {
        tasks.values.forEach { $0.cancel() }
        tasks = [:]
    }

    /// Loads the signed-in account, unless it is already set or a load is
    /// running. The background loop calls this on every pass until it works.
    /// With no tracked repositories no loop runs, so nothing retries; nothing
    /// account-dependent shows then.
    public func refreshAccountIfNeeded() async {
        guard workspace.account == nil, !isLoadingAccount else { return }
        isLoadingAccount = true
        defer { isLoadingAccount = false }
        do {
            workspace.account = try await github.currentUser()
        } catch {
            logger.error("Account failed: \(error.localizedDescription)")
        }
    }

    // MARK: Private

    private func sync(_ repository: Repository, force: Bool) async {
        if force { etags[repository.id] = nil }
        do {
            try await refreshIssues(repository)
            workspace.pullRequests[repository.id] = try await github
                .pullRequests(in: repository)
            try await refreshCollaborators(repository)
            workspace.connection = .online
            workspace.syncErrors[repository.id] = nil
        } catch {
            apply(error, for: repository.id)
        }
    }

    private func refreshIssues(
        _ repository: Repository
    ) async throws(GitHubError) {
        let id = repository.id
        let page = try await github.issues(in: repository, etag: etags[id])
        guard let issues = page.issues else { return }
        // Show the issues now; comments follow. The etag and the sync flag
        // wait for every comment fetch, so a failed poll is retried.
        workspace.issues[id] = issues
        let known = commentsFetchedFor[id] ?? [:]
        var fetched: [Int: [Comment]] = [:]
        for issue in issues where known[issue.number] != issue.updatedAt {
            fetched[issue.number] = try await github.comments(
                on: issue.number,
                in: repository
            )
        }
        for (number, comments) in fetched {
            workspace.comments[id, default: [:]][number] = comments
        }
        commentsFetchedFor[id] = Dictionary(
            issues.map { ($0.number, $0.updatedAt) },
            uniquingKeysWith: { first, _ in first }
        )
        etags[id] = page.etag
        workspace.syncedRepositories.insert(id)
        workspace.syncErrors[id] = nil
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

    private func apply(_ error: any Error, for repositoryID: String) {
        logger.error("Refresh failed: \(error.localizedDescription)")
        workspace.syncErrors[repositoryID] = error.localizedDescription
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
