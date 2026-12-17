import SwiftUI

/// The Rex switch and its status.
public struct RexSettingsPane<Model: AppSettingsViewModel>: View {
    private let viewModel: Model

    public init(viewModel: Model) {
        self.viewModel = viewModel
    }

    public var body: some View {
        @Bindable var viewModel = viewModel
        return Form {
            Toggle(
                viewModel.text.rexEnabled,
                isOn: $viewModel.rexEnabled
            )
            LabeledContent(viewModel.text.rexStatus) {
                Text(viewModel.rexStatusText)
            }
        }
        .formStyle(.grouped)
    }
}

#Preview("Typical") {
    RexSettingsPane(viewModel: MockAppSettingsViewModel())
        .frame(width: 520, height: 260)
}

#Preview("Dark") {
    RexSettingsPane(viewModel: MockAppSettingsViewModel())
        .frame(width: 520, height: 260)
        .preferredColorScheme(.dark)
}
