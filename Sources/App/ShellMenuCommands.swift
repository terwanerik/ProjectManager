import SwiftUI

public struct ShellMenuCommands: Commands {
    @FocusedValue(\.shellCommands) private var shell
    @Environment(\.openWindow) private var openWindow

    private let updates: any UpdateService

    public init(updates: any UpdateService) {
        self.updates = updates
    }

    public var body: some Commands {
        CommandGroup(after: .appInfo) {
            Button(
                String(
                    localized: "Shell.Menu.CheckForUpdates",
                    defaultValue: "Check for Updates…"
                )
            ) {
                updates.checkForUpdates()
            }
            .disabled(!updates.canCheckForUpdates)
            Button(
                String(
                    localized: "Shell.Menu.CheckSetup",
                    defaultValue: "Check Setup…"
                )
            ) {
                openWindow(id: "setup")
            }
        }
        CommandGroup(replacing: .newItem) {
            Button(
                String(localized: "Shell.Menu.NewTab", defaultValue: "New Tab")
            ) {
                openWindow(value: WindowTarget.repositories)
            }
            .keyboardShortcut("t")
            Button(
                String(
                    localized: "Shell.Menu.NewIssue",
                    defaultValue: "New Issue"
                )
            ) {
                shell?.newIssue()
            }
            .keyboardShortcut("n")
            .disabled(shell == nil)
        }
        CommandGroup(before: .sidebar) {
            ForEach(Array(RepositorySection.allCases.enumerated()), id: \.1) {
                index, section in
                Button(section.title) { shell?.select(section) }
                    .keyboardShortcut(
                        KeyEquivalent(Character(String(index + 1)))
                    )
                    .disabled(shell == nil)
            }
            Divider()
            Button(
                String(
                    localized: "Shell.Menu.Inspector",
                    defaultValue: "Toggle Inspector"
                )
            ) {
                shell?.toggleInspector()
            }
            .keyboardShortcut("i", modifiers: [.command, .option])
            .disabled(shell == nil)
        }
        CommandMenu(
            String(localized: "Shell.Menu.Issues", defaultValue: "Issues")
        ) {
            Button(
                String(
                    localized: "Shell.Menu.PauseAgents",
                    defaultValue: "Pause Agents"
                )
            ) {
                shell?.togglePause()
            }
            .keyboardShortcut(".")
            .disabled(shell == nil)
            Button(
                String(
                    localized: "Shell.Menu.MoveToTodo",
                    defaultValue: "Move Issue to Todo"
                )
            ) {
                shell?.moveToTodo?()
            }
            .keyboardShortcut(.return)
            .disabled(shell?.moveToTodo == nil)
            Button(
                String(localized: "Shell.Menu.Search", defaultValue: "Search")
            ) {
                shell?.search()
            }
            .keyboardShortcut("f")
            .disabled(shell == nil)
            Button(
                String(
                    localized: "Shell.Menu.Refresh",
                    defaultValue: "Refresh"
                )
            ) {
                shell?.refresh()
            }
            .keyboardShortcut("r")
            .disabled(shell == nil)
        }
    }
}
