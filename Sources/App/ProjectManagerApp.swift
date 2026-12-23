import AppKit
import OSLog
import SwiftUI

/// SwiftUI has no launch or quit hook that works without a window. This
/// starts the app at launch and delays termination until the loop has
/// stopped.
@MainActor
public final class QuitHandler: NSObject, NSApplicationDelegate {
    public var onLaunch: (() async -> Void)?
    public var onQuit: (() async -> Void)?
    public var onReopen: (() -> Void)?

    public func applicationDidFinishLaunching(_ notification: Notification) {
        guard let onLaunch else { return }
        Task { await onLaunch() }
    }

    /// A Finder or Dock relaunch with no window open: show one. Returns
    /// whether AppKit should do its default reopen.
    public func applicationShouldHandleReopen(
        _ sender: NSApplication,
        hasVisibleWindows flag: Bool
    ) -> Bool {
        guard !flag, let onReopen else { return true }
        onReopen()
        return false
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
        let mode = LaunchMode(
            arguments: ProcessInfo.processInfo.arguments,
            environment: ProcessInfo.processInfo.environment
        )
        let environment: AppEnvironment
        switch mode {
        case .live:
            environment = .live()
        case .demo:
            environment = .demo()
        case .testHost:
            let logger = Logger(
                subsystem: Bundle.main.bundleIdentifier ?? "App",
                category: "ProjectManagerApp"
            )
            logger.info("Test host: using the demo environment")
            environment = .demo()
        }
        _environment = State(initialValue: environment)
        quitHandler.onLaunch = { await environment.start() }
        quitHandler.onQuit = { await environment.shutDown() }
    }

    public var body: some Scene {
        let _ = installReopenHandler()
        WindowGroup(for: WindowTarget.self) { $target in
            WindowRootView(environment: environment, target: target)
                .tracksWindowPresence(environment.dockVisibility, id: "main")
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
        .commands { ShellMenuCommands(updates: environment.updates) }

        Window(
            String(
                localized: "Setup.Window.Title",
                defaultValue: "Set Up Project Manager"
            ),
            id: "setup"
        ) {
            FeatureViews.setupWindow(environment: environment)
                .tracksWindowPresence(environment.dockVisibility, id: "setup")
        }
        .windowResizability(.contentSize)

        Settings {
            FeatureViews.appSettings(environment: environment)
                .tracksWindowPresence(
                    environment.dockVisibility,
                    id: "settings"
                )
        }

        MenuBarExtra {
            MenuBarPanel(
                viewModel: DefaultMenuBarViewModel(
                    workspace: environment.workspace
                ),
                openRepository: {
                    environment.dockVisibility.activateForWindow()
                    openWindow(value: WindowTarget.repository(id: $0))
                },
                openApp: {
                    environment.dockVisibility.activateForWindow()
                    openWindow(value: WindowTarget.repositories)
                }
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

    private func installReopenHandler() {
        let environment = environment
        let openWindow = openWindow
        quitHandler.onReopen = {
            environment.dockVisibility.activateForWindow()
            openWindow(value: WindowTarget.repositories)
        }
    }
}
