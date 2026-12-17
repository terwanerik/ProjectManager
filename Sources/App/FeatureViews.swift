import OSLog
import SwiftUI

/// The seam to the feature packages: each root view with its real
/// ViewModel, built from the environment.
@MainActor
public enum FeatureViews {
    public static func repositories(
        environment: AppEnvironment
    ) -> some View {
        RepositoriesScreen(environment: environment)
    }

    public static func makeBoardViewModel(
        environment: AppEnvironment,
        repository: Repository
    ) -> DefaultBoardViewModel {
        DefaultBoardViewModel(
            workspace: environment.workspace,
            repository: repository,
            github: environment.github,
            settingsStore: environment.settingsStore
        )
    }

    /// The window's board, shared with its toolbar and menu commands.
    public static func board<Model: BoardViewModel>(
        viewModel: Model
    ) -> some View {
        BoardView(viewModel: viewModel)
    }

    public static func agents(
        environment: AppEnvironment,
        repository: Repository
    ) -> some View {
        AgentsView(
            viewModel: DefaultAgentsViewModel(
                workspace: environment.workspace,
                repository: repository,
                runner: environment.agentRunner,
                worktrees: environment.worktrees,
                logStore: environment.logStore,
                paths: environment.paths
            )
        )
    }

    public static func actions(
        environment: AppEnvironment,
        repository: Repository
    ) -> some View {
        ActionsView(
            viewModel: DefaultActionsViewModel(
                workspace: environment.workspace,
                repository: repository,
                actions: environment.actions,
                runner: environment.runner,
                settingsStore: environment.settingsStore,
                localRepositories: environment.localRepositories,
                installer: environment.workflowInstaller,
                github: environment.github
            )
        )
    }

    public static func coordinator(
        environment: AppEnvironment,
        repository: Repository
    ) -> some View {
        CoordinatorView(
            viewModel: DefaultCoordinatorViewModel(
                workspace: environment.workspace,
                repository: repository,
                coordinator: environment.coordinator,
                settingsStore: environment.settingsStore
            )
        )
    }

    public static func repositorySettings(
        environment: AppEnvironment,
        repository: Repository
    ) -> some View {
        RepositorySettingsView(
            viewModel: DefaultRepositorySettingsViewModel(
                workspace: environment.workspace,
                repository: repository,
                settingsStore: environment.settingsStore,
                paths: environment.paths,
                localRepositories: environment.localRepositories
            )
        )
    }

    public static func setup(
        environment: AppEnvironment,
        onContinue: @escaping () -> Void
    ) -> some View {
        SetupView(
            viewModel: DefaultSetupViewModel(
                workspace: environment.workspace,
                setupService: environment.setupService,
                settingsStore: environment.settingsStore
            ),
            onContinue: onContinue
        )
    }

    /// The setup window's content; continuing closes the window.
    public static func setupWindow(
        environment: AppEnvironment
    ) -> some View {
        SetupScreen(environment: environment)
    }

    public static func appSettings(
        environment: AppEnvironment
    ) -> some View {
        AppSettingsScreen(environment: environment)
    }
}

/// Opens repository windows and starts loops for newly added repositories.
private struct RepositoriesScreen: View {
    @Environment(\.openWindow) private var openWindow
    private let environment: AppEnvironment
    private let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "App",
        category: "RepositoriesScreen"
    )

    init(environment: AppEnvironment) {
        self.environment = environment
    }

    var body: some View {
        RepositoriesView(
            viewModel: DefaultRepositoriesViewModel(
                workspace: environment.workspace,
                settingsStore: environment.settingsStore,
                github: environment.github,
                localRepositories: environment.localRepositories,
                runner: environment.runner,
                coordinator: environment.coordinator
            ),
            onOpen: { repository in
                openWindow(
                    value: WindowTarget.repository(id: repository.id)
                )
            },
            onLaunchAtLoginChange: setLaunchAtLogin
        )
        .onChange(of: environment.workspace.repositories) {
            environment.loop.reconcile()
        }
    }

    private func setLaunchAtLogin(_ enabled: Bool) {
        Task {
            do {
                try await environment.loginItem.setEnabled(enabled)
            } catch {
                logger.error("Login item: \(error.localizedDescription)")
            }
        }
    }
}

/// Wires the launch-at-login switch to the login item service.
private struct AppSettingsScreen: View {
    @State private var viewModel: DefaultAppSettingsViewModel
    private let environment: AppEnvironment

    init(environment: AppEnvironment) {
        self.environment = environment
        _viewModel = State(
            initialValue: DefaultAppSettingsViewModel(
                workspace: environment.workspace,
                settingsStore: environment.settingsStore,
                coordinator: environment.coordinator
            )
        )
    }

    var body: some View {
        AppSettingsView(viewModel: viewModel) { enabled in
            Task {
                do {
                    try await environment.loginItem.setEnabled(enabled)
                } catch {
                    viewModel.errorMessage = error.localizedDescription
                }
            }
        }
    }
}

/// Closes the setup window once the user continues.
private struct SetupScreen: View {
    @Environment(\.dismissWindow) private var dismissWindow
    private let environment: AppEnvironment

    init(environment: AppEnvironment) {
        self.environment = environment
    }

    var body: some View {
        FeatureViews.setup(environment: environment) {
            dismissWindow(id: SetupScreen.windowID)
        }
    }

    static let windowID = "setup"
}
