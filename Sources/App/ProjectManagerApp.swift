import SwiftUI

@main
public struct ProjectManagerApp: App {
    @State private var environment: AppEnvironment
    @Environment(\.openWindow) private var openWindow

    public init() {
        let isDemo = ProcessInfo.processInfo.arguments.contains("--demo")
        _environment = State(
            initialValue: isDemo ? .demo() : .live()
        )
    }

    public var body: some Scene {
        WindowGroup(for: WindowTarget.self) { $target in
            WindowRootView(environment: environment, target: target)
                .frame(minWidth: 960, minHeight: 600)
                .task { await environment.start() }
        } defaultValue: {
            .repositories
        }
        .commands { ShellMenuCommands() }

        Settings {
            FeatureViews.appSettings(environment: environment)
        }

        MenuBarExtra {
            MenuBarPanel(
                viewModel: DefaultMenuBarViewModel(
                    workspace: environment.workspace
                ),
                openRepository: {
                    openWindow(value: WindowTarget.repository(id: $0))
                },
                openApp: { openWindow(value: WindowTarget.repositories) }
            )
        } label: {
            Image(glyph: .app)
                .accessibilityLabel(
                    String(
                        localized: "Shell.MenuBar.Label",
                        defaultValue: "Project Manager"
                    )
                )
        }
        .menuBarExtraStyle(.window)
    }
}
