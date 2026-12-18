import SwiftUI

/// Notifications, login item and the pipeline's cooldown.
public struct GeneralSettingsPane<Model: AppSettingsViewModel>: View {
    private let viewModel: Model

    public init(viewModel: Model) {
        self.viewModel = viewModel
    }

    public var body: some View {
        @Bindable var viewModel = viewModel
        return Form {
            Toggle(
                viewModel.text.notifications,
                isOn: $viewModel.notificationsEnabled
            )
            Toggle(
                viewModel.text.launchAtLogin,
                isOn: $viewModel.launchAtLogin
            )
            Toggle(
                viewModel.text.autoUpdate,
                isOn: $viewModel.automaticallyChecksForUpdates
            )
            Picker(
                viewModel.text.cooldown,
                selection: $viewModel.cooldownSeconds
            ) {
                ForEach(viewModel.cooldownOptions) {
                    Text($0.title).tag($0.value)
                }
            }
        }
        .formStyle(.grouped)
    }
}

#Preview("Typical") {
    GeneralSettingsPane(viewModel: MockAppSettingsViewModel())
        .frame(width: 520, height: 260)
}

#Preview("Dark") {
    GeneralSettingsPane(viewModel: MockAppSettingsViewModel())
        .frame(width: 520, height: 260)
        .preferredColorScheme(.dark)
}
