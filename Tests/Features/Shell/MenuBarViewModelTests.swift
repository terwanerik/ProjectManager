import AppKit
import Testing

@testable import ProjectManager

@MainActor
struct MenuBarViewModelTests {
    @Test func quitTitleIsLocalized() {
        let model = DefaultMenuBarViewModel(
            workspace: Workspace(),
            terminate: {}
        )
        #expect(model.quitTitle == "Quit Project Manager")
    }

    @Test func quitCallsTerminatorOnce() {
        var count = 0
        let model = DefaultMenuBarViewModel(
            workspace: Workspace(),
            terminate: { count += 1 }
        )
        model.quit()
        #expect(count == 1)
    }
}

@MainActor
struct QuitHandlerReopenTests {
    @Test func reopenWithoutWindowsCallsClosure() {
        let handler = QuitHandler()
        var count = 0
        handler.onReopen = { count += 1 }
        let result = handler.applicationShouldHandleReopen(
            NSApplication.shared,
            hasVisibleWindows: false
        )
        #expect(count == 1)
        #expect(result == false)
    }

    @Test func reopenWithWindowsDoesNothing() {
        let handler = QuitHandler()
        var count = 0
        handler.onReopen = { count += 1 }
        _ = handler.applicationShouldHandleReopen(
            NSApplication.shared,
            hasVisibleWindows: true
        )
        #expect(count == 0)
    }
}
