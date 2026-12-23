import SwiftUI

/// Notifications, login item and the pipeline's cooldown.
public struct GeneralSettingsPane<Model: AppSettingsViewModel>: View {
    private let viewModel: Model

    public init(viewModel: Model) {
        self.viewModel = viewModel
    }

    public var body: some View {
        @Bindable var viewModel = viewModel
        let range = viewModel.usageLimitRange
        let limit = Binding<Double>(
            get: { Double(viewModel.usageLimitPercent) },
            set: { viewModel.usageLimitPercent = Int($0.rounded()) }
        )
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
            Section {
                LabeledContent(viewModel.text.usageLimit) {
                    HStack(spacing: Padding.xs) {
                        Slider(
                            value: limit,
                            in: Double(range.lowerBound)
                                ... Double(range.upperBound),
                            step: Double(viewModel.usageLimitStep)
                        )
                        Text(viewModel.usageLimitValueText)
                            .font(.pmCallout)
                            .monospacedDigit()
                            .frame(minWidth: 44, alignment: .trailing)
                    }
                }
                Toggle(
                    viewModel.text.usageOverride,
                    isOn: $viewModel.usageOverrideActive
                )
            } footer: {
                VStack(alignment: .leading) {
                    Text(viewModel.usageLimitText)
                    Text(viewModel.text.usageLimitHelp)
                }
            }
        }
        .formStyle(.grouped)
    }
}

#Preview("Typical") {
    GeneralSettingsPane(viewModel: MockAppSettingsViewModel())
        .frame(width: 520, height: 400)
}

#Preview("Dark") {
    GeneralSettingsPane(viewModel: MockAppSettingsViewModel())
        .frame(width: 520, height: 400)
        .preferredColorScheme(.dark)
}
