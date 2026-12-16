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
        @Bindable var viewModel = viewModel
        TabView {
            Tab(viewModel.text.general, image: "Glyph/settings") {
                Form {
                    Toggle(
                        viewModel.text.notifications,
                        isOn: $viewModel.notificationsEnabled
                    )
                    Toggle(
                        viewModel.text.launchAtLogin,
                        isOn: $viewModel.launchAtLogin
                    )
                }
                .formStyle(.grouped)
            }
            Tab(viewModel.text.github, image: "Glyph/pr") {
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
            Tab(viewModel.text.claude, image: "Glyph/code") {
                Form {
                    TextField(
                        viewModel.text.claudePath,
                        text: $viewModel.claudePath,
                        prompt: Text(viewModel.text.claudePathPlaceholder)
                    )
                    .font(.pmLog)
                }
                .formStyle(.grouped)
            }
            Tab(viewModel.text.rex, image: "Glyph/mac") {
                Form {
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
        .frame(width: 520, height: 260)
        .task { await viewModel.refresh() }
        .onChange(of: viewModel.claudePath) { save() }
        .onChange(of: viewModel.rexEnabled) { save() }
        .onChange(of: viewModel.notificationsEnabled) { save() }
        .onChange(of: viewModel.launchAtLogin) { _, value in
            onLaunchAtLoginChange(value)
            save()
        }
    }

    private func save() {
        Task { await viewModel.save() }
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
