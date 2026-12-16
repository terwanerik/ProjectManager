import Foundation

/// The composition root. Phase 3 replaces `live()` with real services.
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
        loginItem: any LoginItemService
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
    }

    /// `--demo`: the screenshot sample behind mocks.
    public static func demo() -> AppEnvironment {
        mocked(DemoData.workspace())
    }

    public static func live() -> AppEnvironment {
        // Phase 3: real services
        mocked(DemoData.workspace())
    }

    private static func mocked(_ workspace: Workspace) -> AppEnvironment {
        AppEnvironment(
            workspace: workspace,
            github: MockGitHubService(
                repositories: workspace.repositories + workspace.available,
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
            loginItem: MockLoginItemService()
        )
    }
}
