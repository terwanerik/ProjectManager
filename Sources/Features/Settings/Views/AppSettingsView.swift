import SwiftUI

public struct AppSettingsView<Model: AppSettingsViewModel>: View {
    @State private var viewModel: Model
    private let onLaunchAtLoginChange: (Bool) -> Void

    public init(
        viewModel: Model,
        onLaunchAtLoginChange: @escaping (Bool) -> Void = { _ in }
    ) {
        _viewModel = State(initialValue: viewModel)
        self.onLaunchAtLoginChange = onLaunchAtLoginChange
    }

    public var body: some View {
        TabView {
            Tab(viewModel.text.general, image: "Glyph/settings") {
                GeneralSettingsPane(viewModel: viewModel)
            }
            Tab(viewModel.text.github, image: "Glyph/pr") {
                GitHubSettingsPane(viewModel: viewModel)
            }
            Tab(viewModel.text.claude, image: "Glyph/code") {
                ClaudeSettingsPane(viewModel: viewModel)
            }
            Tab(viewModel.text.rex, image: "Glyph/mac") {
                RexSettingsPane(viewModel: viewModel)
            }
        }
        .frame(width: 520, height: 260)
        .savesAppSettings(
            viewModel,
            onLaunchAtLoginChange: onLaunchAtLoginChange
        )
    }
}

#Preview("Signed in") {
    AppSettingsView(viewModel: MockAppSettingsViewModel())
}

#Preview("Signed out") {
    AppSettingsView(
        viewModel: MockAppSettingsViewModel(
            signedIn: false,
            rexRunning: false
        )
    )
}

#Preview("Long strings") {
    AppSettingsView(
        viewModel: MockAppSettingsViewModel(
            claudePath: "/Users/someone-with-a-long-name/.local/share/"
                + "versions/claude/2.1.348/bin/claude"
        )
    )
}

#Preview("Dark") {
    AppSettingsView(viewModel: MockAppSettingsViewModel())
        .preferredColorScheme(.dark)
}
