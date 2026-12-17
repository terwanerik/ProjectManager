import AppKit
import SwiftUI

/// SwiftUI has no launch or quit hook that works without a window. This
/// starts the app at launch and delays termination until the runners have
/// stopped.
@MainActor
public final class QuitHandler: NSObject, NSApplicationDelegate {
    public var onLaunch: (() async -> Void)?
    public var onQuit: (() async -> Void)?

    public func applicationDidFinishLaunching(_ notification: Notification) {
        guard let onLaunch else { return }
        Task { await onLaunch() }
    }

    public func applicationShouldTerminate(
        _ sender: NSApplication
    ) -> NSApplication.TerminateReply {
        guard let onQuit else { return .terminateNow }
        Task {
            await onQuit()
            sender.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }
}

@main
public struct ProjectManagerApp: App {
    @State private var environment: AppEnvironment
    @NSApplicationDelegateAdaptor private var quitHandler: QuitHandler
    @Environment(\.openWindow) private var openWindow

    public init() {
        let isDemo = ProcessInfo.processInfo.arguments.contains("--demo")
        let environment: AppEnvironment = isDemo ? .demo() : .live()
        _environment = State(initialValue: environment)
        quitHandler.onLaunch = { await environment.start() }
        quitHandler.onQuit = { await environment.shutDown() }
    }

    public var body: some Scene {
        WindowGroup(for: WindowTarget.self) { $target in
            WindowRootView(environment: environment, target: target)
                .frame(minWidth: 960, minHeight: 600)
                .task {
                    await environment.start()
                    if await environment.needsSetup() {
                        openWindow(id: "setup")
                    }
                }
        } defaultValue: {
            .repositories
        }
        .commands { ShellMenuCommands() }

        Window(
            String(
                localized: "Setup.Window.Title",
                defaultValue: "Set Up Project Manager"
            ),
            id: "setup"
        ) {
            FeatureViews.setupWindow(environment: environment)
        }
        .windowResizability(.contentSize)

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
