import SwiftUI

/// The seam to the feature packages. Phase 3 replaces each body with the
/// feature's root view and its Default…ViewModel.
@MainActor
public enum FeatureViews {
    public static func repositories(
        environment: AppEnvironment
    ) -> some View {
        Text(
            String(
                localized: "Shell.Placeholder.Repositories",
                defaultValue: "Repositories"
            )
        )
    }

    public static func board(
        environment: AppEnvironment,
        repository: Repository
    ) -> some View {
        Text(
            String(
                localized: "Shell.Placeholder.Board",
                defaultValue: "Board"
            )
        )
    }

    public static func agents(
        environment: AppEnvironment,
        repository: Repository
    ) -> some View {
        Text(
            String(
                localized: "Shell.Placeholder.Agents",
                defaultValue: "Agents"
            )
        )
    }

    public static func actions(
        environment: AppEnvironment,
        repository: Repository
    ) -> some View {
        Text(
            String(
                localized: "Shell.Placeholder.Actions",
                defaultValue: "Actions"
            )
        )
    }

    public static func coordinator(
        environment: AppEnvironment,
        repository: Repository
    ) -> some View {
        Text(
            String(
                localized: "Shell.Placeholder.Coordinator",
                defaultValue: "Coordinator"
            )
        )
    }

    public static func repositorySettings(
        environment: AppEnvironment,
        repository: Repository
    ) -> some View {
        Text(
            String(
                localized: "Shell.Placeholder.RepositorySettings",
                defaultValue: "Settings"
            )
        )
    }

    public static func appSettings(
        environment: AppEnvironment
    ) -> some View {
        Text(
            String(
                localized: "Shell.Placeholder.AppSettings",
                defaultValue: "App settings"
            )
        )
    }
}
