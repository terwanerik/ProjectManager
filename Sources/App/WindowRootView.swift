import SwiftUI

/// The content of one window: the Repositories tab or a repository.
public struct WindowRootView: View {
    private let environment: AppEnvironment
    private let target: WindowTarget

    public init(environment: AppEnvironment, target: WindowTarget) {
        self.environment = environment
        self.target = target
    }

    public var body: some View {
        switch target {
        case .repositories:
            FeatureViews.repositories(environment: environment)
                .background(
                    WindowTabbing(
                        title: String(
                            localized: "Shell.Window.Repositories",
                            defaultValue: "Repositories"
                        ),
                        needsAttention: false
                    )
                )
        case .repository(let id):
            if let repository = environment.workspace.repositories
                .first(where: { $0.id == id })
            {
                RepositoryWindowView(
                    viewModel: DefaultShellViewModel(
                        workspace: environment.workspace,
                        repository: repository,
                        runner: environment.runner
                    )
                ) { section in
                    detail(section, repository: repository)
                }
            } else {
                ContentUnavailableView(
                    String(
                        localized: "Shell.Window.NotTracked",
                        defaultValue: "Repository not tracked"
                    ),
                    image: GlyphName.repos.assetName
                )
            }
        }
    }

    @ViewBuilder
    private func detail(
        _ section: RepositorySection,
        repository: Repository
    ) -> some View {
        switch section {
        case .board:
            FeatureViews.board(environment: environment, repository: repository)
        case .agents:
            FeatureViews.agents(
                environment: environment,
                repository: repository
            )
        case .actions:
            FeatureViews.actions(
                environment: environment,
                repository: repository
            )
        case .coordinator:
            FeatureViews.coordinator(
                environment: environment,
                repository: repository
            )
        case .settings:
            FeatureViews.repositorySettings(
                environment: environment,
                repository: repository
            )
        }
    }
}
