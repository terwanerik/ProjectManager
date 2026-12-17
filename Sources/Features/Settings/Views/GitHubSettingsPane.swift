import SwiftUI

/// The GitHub account.
public struct GitHubSettingsPane<Model: AppSettingsViewModel>: View {
    private let viewModel: Model

    public init(viewModel: Model) {
        self.viewModel = viewModel
    }

    public var body: some View {
        Form {
            LabeledContent(viewModel.text.account) {
                Text(viewModel.accountText)
                    .foregroundStyle(
                        viewModel.isSignedIn ? Palette.ok : Palette.fail
                    )
            }
        }
        .formStyle(.grouped)
    }
}

#Preview("Typical") {
    GitHubSettingsPane(viewModel: MockAppSettingsViewModel())
        .frame(width: 520, height: 260)
}

#Preview("Dark") {
    GitHubSettingsPane(viewModel: MockAppSettingsViewModel())
        .frame(width: 520, height: 260)
        .preferredColorScheme(.dark)
}
