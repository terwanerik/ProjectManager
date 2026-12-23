import SwiftUI

/// Loads the Rex status and saves every change to the app settings.
private struct SavesAppSettings<Model: AppSettingsViewModel>: ViewModifier {
    let viewModel: Model
    let onLaunchAtLoginChange: (Bool) -> Void

    func body(content: Content) -> some View {
        content
            .task { await viewModel.refresh() }
            .onChange(of: viewModel.claudePath) { save() }
            .onChange(of: viewModel.rexEnabled) { save() }
            .onChange(of: viewModel.notificationsEnabled) { save() }
            .onChange(of: viewModel.cooldownSeconds) { save() }
            .onChange(of: viewModel.usageLimitPercent) { save() }
            .onChange(of: viewModel.usageOverrideActive) { save() }
            .onChange(of: viewModel.launchAtLogin) { _, value in
                onLaunchAtLoginChange(value)
                save()
            }
    }

    private func save() {
        Task { await viewModel.save() }
    }
}

extension View {
    public func savesAppSettings<Model: AppSettingsViewModel>(
        _ viewModel: Model,
        onLaunchAtLoginChange: @escaping (Bool) -> Void
    ) -> some View {
        modifier(
            SavesAppSettings(
                viewModel: viewModel,
                onLaunchAtLoginChange: onLaunchAtLoginChange
            )
        )
    }
}
