import Foundation
import OSLog

/// The composition root: real services in `live()`, mocks in `demo()`.
@MainActor
public final class AppEnvironment {
    public let workspace: Workspace
    public let github: any GitHubService
    public let tokens: any TokenProvider
    public let settingsStore: any SettingsStore
    public let runner: any RunnerService
    public let pipeline: any PipelineEngine
    public let agentRunner: any AgentRunner
    public let runStore: any RunStore
    public let logStore: any LogStore
    public let worktrees: any WorktreeService
    public let actions: any ActionsService
    public let coordinator: any CoordinatorService
    public let notifications: any NotificationService
    public let loginItem: any LoginItemService
    public let localRepositories: any LocalRepositoryService
    public let workflowInstaller: any WorkflowInstaller
    public let setupService: any SetupService
    public let paths: AppPaths
    public let sync: GitHubSync
    public let driver: PipelineDriver
    public let loop: BackgroundLoop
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
        runner: any RunnerService,
        pipeline: any PipelineEngine,
        agentRunner: any AgentRunner,
        runStore: any RunStore,
        logStore: any LogStore,
        worktrees: any WorktreeService,
        actions: any ActionsService,
        coordinator: any CoordinatorService,
        notifications: any NotificationService,
        loginItem: any LoginItemService,
        localRepositories: any LocalRepositoryService,
        workflowInstaller: any WorkflowInstaller,
        setupService: any SetupService,
        paths: AppPaths,
        sync: GitHubSync,
        driver: PipelineDriver,
        loop: BackgroundLoop,
        locator: DefaultExecutableLocator? = nil,
        isLive: Bool = false
    ) {
        self.workspace = workspace
        self.github = github
        self.tokens = tokens
        self.settingsStore = settingsStore
        self.runner = runner
        self.pipeline = pipeline
        self.agentRunner = agentRunner
        self.runStore = runStore
        self.logStore = logStore
        self.worktrees = worktrees
        self.actions = actions
        self.coordinator = coordinator
        self.notifications = notifications
        self.loginItem = loginItem
        self.localRepositories = localRepositories
        self.workflowInstaller = workflowInstaller
        self.setupService = setupService
        self.paths = paths
        self.sync = sync
        self.driver = driver
        self.loop = loop
        self.locator = locator
        self.isLive = isLive
    }

    /// `--demo`: the screenshot sample behind mocks; no loop runs.
    public static func demo() -> AppEnvironment {
        let workspace = DemoData.workspace()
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
            runner: MockRunnerService(states: workspace.runnerStates),
            pipeline: MockPipelineEngine(),
            agentRunner: MockAgentRunner(),
            runStore: MockRunStore(runs: workspace.runs),
            logStore: MockLogStore(logs: workspace.logs),
            worktrees: MockWorktreeService(),
            actions: MockActionsService(
                workflows: workspace.workflows,
                runs: workspace.workflowRuns
            ),
            coordinator: MockCoordinatorService(
                messages: workspace.coordinator
            ),
            notifications: MockNotificationService(),
            loginItem: MockLoginItemService(),
            localRepositories: MockLocalRepositoryService(),
            workflowInstaller: MockWorkflowInstaller(),
            setupService: MockSetupService(),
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
            runner: DefaultRunnerService(
                paths: paths,
                processRunner: processRunner,
                http: ActionsHTTP(tokenProvider: tokens)
            ),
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
            actions: DefaultActionsService(
                http: ActionsHTTP(tokenProvider: tokens)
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
            workflowInstaller: DefaultWorkflowInstaller(github: github),
            setupService: DefaultSetupService(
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
        do {
            workspace.account = try await github.currentUser()
        } catch {
            logger.error("Account failed: \(error.localizedDescription)")
        }
        await loadRepositories()
        await driver.resumeInterrupted()
        loop.reconcile()
        // Last: the permission prompt waits for the user.
        _ = await notifications.requestAuthorization()
    }

    /// Quit: stops polling, then every tracked repository's runner.
    public func shutDown() async {
        guard isLive else { return }
        loop.stop()
        for repository in workspace.repositories {
            await runner.stop(for: repository)
        }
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
    /// misses (it holds only the first 100) is fetched on its own.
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
        runner: any RunnerService,
        pipeline: any PipelineEngine,
        agentRunner: any AgentRunner,
        runStore: any RunStore,
        logStore: any LogStore,
        worktrees: any WorktreeService,
        actions: any ActionsService,
        coordinator: any CoordinatorService,
        notifications: any NotificationService,
        loginItem: any LoginItemService,
        localRepositories: any LocalRepositoryService,
        workflowInstaller: any WorkflowInstaller,
        setupService: any SetupService,
        paths: AppPaths,
        locator: DefaultExecutableLocator?,
        isLive: Bool
    ) -> AppEnvironment {
        let sync = GitHubSync(workspace: workspace, github: github)
        let driver = PipelineDriver(
            workspace: workspace,
            github: github,
            actions: actions,
            runner: agentRunner,
            worktrees: worktrees,
            runStore: runStore,
            paths: paths,
            // The agent runner writes the sandbox settings itself.
            writeSettings: {
                $0.deletingLastPathComponent()
                    .appending(path: "\($0.lastPathComponent).settings.json")
            },
            engine: pipeline,
            collaborators: { sync.collaborators(for: $0) }
        )
        return AppEnvironment(
            workspace: workspace,
            github: github,
            tokens: tokens,
            settingsStore: settingsStore,
            runner: runner,
            pipeline: pipeline,
            agentRunner: agentRunner,
            runStore: runStore,
            logStore: logStore,
            worktrees: worktrees,
            actions: actions,
            coordinator: coordinator,
            notifications: notifications,
            loginItem: loginItem,
            localRepositories: localRepositories,
            workflowInstaller: workflowInstaller,
            setupService: setupService,
            paths: paths,
            sync: sync,
            driver: driver,
            loop: BackgroundLoop(
                workspace: workspace,
                sync: sync,
                actions: actions,
                runner: runner,
                driver: driver,
                notifications: notifications
            ),
            locator: locator,
            isLive: isLive
        )
    }
}
