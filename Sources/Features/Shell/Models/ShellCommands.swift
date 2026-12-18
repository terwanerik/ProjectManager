import SwiftUI

/// What the menu commands can do in the focused repository window.
public struct ShellCommands {
    public var select: (RepositorySection) -> Void
    public var newIssue: () -> Void
    public var toggleInspector: () -> Void
    public var togglePause: () -> Void
    /// Nil until the Board reports a selected issue; disables the command.
    public var moveToTodo: (() -> Void)?
    public var search: () -> Void
    public var refresh: () -> Void

    public init(
        select: @escaping (RepositorySection) -> Void,
        newIssue: @escaping () -> Void,
        toggleInspector: @escaping () -> Void,
        togglePause: @escaping () -> Void,
        moveToTodo: (() -> Void)? = nil,
        search: @escaping () -> Void,
        refresh: @escaping () -> Void
    ) {
        self.select = select
        self.newIssue = newIssue
        self.toggleInspector = toggleInspector
        self.togglePause = togglePause
        self.moveToTodo = moveToTodo
        self.search = search
        self.refresh = refresh
    }
}

extension FocusedValues {
    @Entry public var shellCommands: ShellCommands?
}
