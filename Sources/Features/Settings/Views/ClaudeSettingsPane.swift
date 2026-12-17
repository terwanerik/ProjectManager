import SwiftUI

/// Where Claude Code lives.
public struct ClaudeSettingsPane<Model: AppSettingsViewModel>: View {
    private let viewModel: Model

    public init(viewModel: Model) {
        self.viewModel = viewModel
    }

    public var body: some View {
        @Bindable var viewModel = viewModel
        return Form {
            TextField(
                viewModel.text.claudePath,
                text: $viewModel.claudePath,
                prompt: Text(viewModel.text.claudePathPlaceholder)
            )
            .font(.pmLog)
        }
        .formStyle(.grouped)
    }
}

#Preview("Typical") {
    ClaudeSettingsPane(viewModel: MockAppSettingsViewModel())
        .frame(width: 520, height: 260)
}

#Preview("Dark") {
    ClaudeSettingsPane(viewModel: MockAppSettingsViewModel())
        .frame(width: 520, height: 260)
        .preferredColorScheme(.dark)
}
