import Foundation
import OSLog

/// The composition root: real services in `live()`, mocks in `demo()`.
@MainActor
public final class AppEnvironment {
    public let workspace: Workspace
    public let github: any GitHubService
    public let tokens: any TokenProvider
    public let settingsStore: any SettingsStore
    public let pipeline: any PipelineEngine
    public let agentRunner: any AgentRunner
    public let runStore: any RunStore
    public let logStore: any LogStore
    public let worktrees: any WorktreeService
    public let coordinator: any CoordinatorService
    public let notifications: any NotificationService
    public let loginItem: any LoginItemService
    public let localRepositories: any LocalRepositoryService
    public let setupService: any SetupService
    public let updates: any UpdateService
    public let dockVisibility: any DockVisibilityService
    public let usage: any UsageService
    public let paths: AppPaths
    public let sync: GitHubSync
    public let driver: PipelineDriver
    public let loop: BackgroundLoop
    public let usagePoller: UsagePoller
    /// Set when startup could not load settings; nothing shows it yet.
    public private(set) var startupError: String?

    private let locator: DefaultExecutableLocator?
    private let isLive: Bool
    private var startTask: Task<Void, Never>?
    private let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "App",
        category: "AppEnvironment"
    )

    public init(
        workspace: Workspace,
        github: any GitHubService,
        tokens: any TokenProvider,
        settingsStore: any SettingsStore,
        pipeline: any PipelineEngine,
        agentRunner: any AgentRunner,
        runStore: any RunStore,
        logStore: any LogStore,
        worktrees: any WorktreeService,
        coordinator: any CoordinatorService,
        notifications: any NotificationService,
        loginItem: any LoginItemService,
        localRepositories: any LocalRepositoryService,
        setupService: any SetupService,
        updates: any UpdateService,
        dockVisibility: any DockVisibilityService,
        usage: any UsageService,
        paths: AppPaths,
        sync: GitHubSync,
        driver: PipelineDriver,
        loop: BackgroundLoop,
        usagePoller: UsagePoller,
        locator: DefaultExecutableLocator? = nil,
        isLive: Bool = false
    ) {
        self.workspace = workspace
        self.github = github
        self.tokens = tokens
        self.settingsStore = settingsStore
        self.pipeline = pipeline
        self.agentRunner = agentRunner
        self.runStore = runStore
        self.logStore = logStore
        self.worktrees = worktrees
        self.coordinator = coordinator
        self.notifications = notifications
        self.loginItem = loginItem
        self.localRepositories = localRepositories
        self.setupService = setupService
        self.updates = updates
        self.dockVisibility = dockVisibility
        self.usage = usage
        self.paths = paths
        self.sync = sync
        self.driver = driver
        self.loop = loop
        self.usagePoller = usagePoller
        self.locator = locator
        self.isLive = isLive
    }

    /// `--demo`: the screenshot sample behind mocks; no loop runs.
    public static func demo() -> AppEnvironment {
        let workspace = DemoData.workspace()
        let usage = ClaudeUsage(
            session: UsageWindow(
                percent: 62,
                resetsAt: Date.now.addingTimeInterval(3600)
            ),
            week: UsageWindow(
                percent: 34,
                resetsAt: Date.now.addingTimeInterval(3 * 86400)
            )
        )
        workspace.usage = usage
        return make(
            workspace: workspace,
            github: MockGitHubService(
                repositories: workspace.repositories,
                issues: workspace.issues,
                comments: workspace.comments,
                pullRequests: workspace.pullRequests
            ),
            tokens: MockTokenProvider(),
            settingsStore: MockSettingsStore(
                settings: workspace.settings,
                proposal: workspace.settingsProposal
            ),
            pipeline: MockPipelineEngine(),
            agentRunner: MockAgentRunner(),
            runStore: MockRunStore(runs: workspace.runs),
            logStore: MockLogStore(logs: workspace.logs),
            worktrees: MockWorktreeService(),
            coordinator: MockCoordinatorService(
                messages: workspace.coordinator
            ),
            notifications: MockNotificationService(),
            loginItem: MockLoginItemService(),
            localRepositories: MockLocalRepositoryService(),
            setupService: MockSetupService(),
            updates: MockUpdateService(),
            dockVisibility: MockDockVisibilityService(),
            usage: MockUsageService(usage: usage),
            paths: .standard,
            locator: nil,
            isLive: false
        )
    }

    public static func live() -> AppEnvironment {
        let paths = AppPaths.standard
        let processRunner = DefaultProcessRunner()
        let locator = DefaultExecutableLocator(runner: processRunner)
        let tokens = DefaultTokenProvider(
            runner: processRunner,
            locator: locator
        )
        let settingsStore = DefaultSettingsStore(paths: paths)
        let logStore = DefaultLogStore()
        let github = DefaultGitHubService(
            tokens: tokens,
            http: DefaultHTTPClient()
        )
        return make(
            workspace: Workspace(),
            github: github,
            tokens: tokens,
            settingsStore: settingsStore,
            pipeline: DefaultPipelineEngine(),
            agentRunner: DefaultAgentRunner(
                runner: processRunner,
                locator: locator,
                paths: paths,
                tokens: tokens,
                logs: logStore
            ),
            runStore: DefaultRunStore(url: paths.runs),
            logStore: logStore,
            worktrees: DefaultWorktreeService(
                runner: processRunner,
                locator: locator,
                paths: paths
            ),
            coordinator: DefaultCoordinatorService(
                runner: processRunner,
                locator: locator,
                settings: settingsStore,
                paths: paths
            ),
            notifications: DefaultNotificationService(),
            loginItem: DefaultLoginItemService(),
            localRepositories: DefaultLocalRepositoryService(
                runner: processRunner,
                locator: locator
            ),
            setupService: DefaultSetupService(
                runner: processRunner,
                locator: locator
            ),
            updates: DefaultUpdateService(),
            dockVisibility: DefaultDockVisibilityService(),
            usage: DefaultUsageService(
                runner: processRunner,
                locator: locator
            ),
            paths: paths,
            locator: locator,
            isLive: true
        )
    }

    /// Whether the setup window should open: not seen yet, or a required
    /// check fails. Never in demo mode.
    public func needsSetup() async -> Bool {
        guard isLive else { return false }
        let checks = await setupService.runChecks()
        let failing = checks.contains {
            if !$0.isRequired { return false }
            if case .ok = $0.status { return false }
            return $0.status != .notApplicable
        }
        return !workspace.settings.hasCompletedSetup || failing
    }

    /// Loads settings and repositories, then starts the background loop.
    /// Live only, and only once; later callers wait for that first run, so
    /// the settings are loaded when this returns.
    public func start() async {
        guard isLive else { return }
        let task = startTask ?? Task { await load() }
        startTask = task
        await task.value
    }

    private func load() async {
        await loadSettings()
        workspace.repositories = workspace.settings.repositories.map {
            Self.placeholder(for: $0.repositoryID)
        }
        await sync.refreshAccountIfNeeded()
        await loadRepositories()
        await driver.resumeInterrupted()
        loop.reconcile()
        usagePoller.start()
        // Last: the permission prompt waits for the user.
        _ = await notifications.requestAuthorization()
    }

    /// Quit: stops polling.
    public func shutDown() async {
        guard isLive else { return }
        loop.stop()
        usagePoller.stop()
    }

    private func loadSettings() async {
        do {
            workspace.settings = try await settingsStore.load()
        } catch {
            logger.error("Settings failed: \(error.localizedDescription)")
            startupError = error.localizedDescription
        }
        let path = workspace.settings.claudePath
        if !path.isEmpty { await locator?.setOverride(path, for: "claude") }
    }

    /// Swaps the placeholders for GitHub's repositories. One that the list
    /// misses (no access, or SSO not authorised) is fetched on its own.
    private func loadRepositories() async {
        var byID: [String: Repository] = [:]
        do {
            for repository in try await github.repositories() {
                byID[repository.id] = byID[repository.id] ?? repository
            }
        } catch {
            logger.error(
                "Repositories failed: \(error.localizedDescription)"
            )
        }
        for repository in workspace.repositories
        where repository.isPlaceholder && byID[repository.id] == nil {
            do {
                byID[repository.id] = try await github.repository(
                    repository.id
                )
            } catch {
                logger.error(
                    "Repository failed: \(error.localizedDescription)"
                )
            }
        }
        workspace.repositories = workspace.repositories.map {
            byID[$0.id] ?? $0
        }
    }

    private static func placeholder(for id: String) -> Repository {
        let parts = id.split(separator: "/", maxSplits: 1).map(String.init)
        return Repository(
            id: id,
            owner: parts.first ?? "",
            name: parts.last ?? id,
            isPrivate: false,
            defaultBranch: "main",
            isPlaceholder: true
        )
    }

    private static func make(
        workspace: Workspace,
        github: any GitHubService,
        tokens: any TokenProvider,
        settingsStore: any SettingsStore,
        pipeline: any PipelineEngine,
        agentRunner: any AgentRunner,
        runStore: any RunStore,
        logStore: any LogStore,
        worktrees: any WorktreeService,
        coordinator: any CoordinatorService,
        notifications: any NotificationService,
        loginItem: any LoginItemService,
        localRepositories: any LocalRepositoryService,
        setupService: any SetupService,
        updates: any UpdateService,
        dockVisibility: any DockVisibilityService,
        usage: any UsageService,
        paths: AppPaths,
        locator: DefaultExecutableLocator?,
        isLive: Bool
    ) -> AppEnvironment {
        let sync = GitHubSync(workspace: workspace, github: github)
        let driver = PipelineDriver(
            workspace: workspace,
            github: github,
            runner: agentRunner,
            worktrees: worktrees,
            runStore: runStore,
            paths: paths,
            // The agent runner writes the permission settings itself.
            writeSettings: { paths.settingsFile(forWorktree: $0) },
            engine: pipeline,
            collaborators: { sync.collaborators(for: $0) }
        )
        let poller = UsagePoller(
            workspace: workspace,
            service: usage,
            settingsStore: settingsStore
        )
        return AppEnvironment(
            workspace: workspace,
            github: github,
            tokens: tokens,
            settingsStore: settingsStore,
            pipeline: pipeline,
            agentRunner: agentRunner,
            runStore: runStore,
            logStore: logStore,
            worktrees: worktrees,
            coordinator: coordinator,
            notifications: notifications,
            loginItem: loginItem,
            localRepositories: localRepositories,
            setupService: setupService,
            updates: updates,
            dockVisibility: dockVisibility,
            usage: usage,
            paths: paths,
            sync: sync,
            driver: driver,
            loop: BackgroundLoop(
                workspace: workspace,
                sync: sync,
                driver: driver,
                notifications: notifications,
                onRunFinished: { poller.pollNow() }
            ),
            usagePoller: poller,
            locator: locator,
            isLive: isLive
        )
    }
}
