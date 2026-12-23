import AppKit
import Foundation
import Testing
@testable import ProjectManager

@MainActor
struct MenuBarViewModelTests {
    private func makeWorkspace(
        usage: ClaudeUsage? = nil,
        limit: Int = 80
    ) -> Workspace {
        let workspace = Workspace()
        workspace.usage = usage
        workspace.settings.usageLimitPercent = limit
        return workspace
    }

    @Test func blockedIssuesBecomeRows() {
        let repository = DemoData.fieldnote
        let workspace = Workspace(repositories: [repository])
        workspace.issues[repository.id] = [
            Issue(
                number: 7,
                nodeID: "n7",
                repositoryID: repository.id,
                title: "Add the login form",
                body: "",
                author: "me",
                status: .inProgress,
                labels: [IssueLabel.blocked],
                assignees: [],
                updatedAt: Date(timeIntervalSince1970: 0)
            )
        ]
        let rows = DefaultMenuBarViewModel(workspace: workspace).blockedRows
        #expect(rows.count == 1)
        #expect(rows.first?.isBlocked == true)
        #expect(rows.first?.heading == "#7 · Add the login form")
        #expect(rows.first?.repositoryID == repository.id)
    }

    @Test func noUsageMeansNoFractionAndNoRows() {
        let model = DefaultMenuBarViewModel(workspace: makeWorkspace())
        #expect(model.usageFraction == nil)
        #expect(model.usageRows.isEmpty)
        #expect(model.isOverLimit == false)
        #expect(model.pausedText.isEmpty)
    }

    @Test func fractionIsTheHighestWindow() {
        let usage = ClaudeUsage(
            session: UsageWindow(percent: 23),
            week: UsageWindow(percent: 61)
        )
        let model = DefaultMenuBarViewModel(
            workspace: makeWorkspace(usage: usage, limit: 75)
        )
        #expect(model.usageFraction == 0.61)
        #expect(model.limitFraction == 0.75)
    }

    @Test func rowsListSessionAndWeekWhenPresent() {
        let reset = Date.now.addingTimeInterval(600)
        let usage = ClaudeUsage(
            session: UsageWindow(percent: 23, resetsAt: reset),
            week: UsageWindow(percent: 61)
        )
        let model = DefaultMenuBarViewModel(
            workspace: makeWorkspace(usage: usage)
        )
        let rows = model.usageRows
        #expect(rows.map(\.id) == ["session", "week"])
        #expect(rows[0].fraction == 0.23)
        #expect(rows[0].value.contains("23"))
        #expect(rows[0].detail.isEmpty == false)
        #expect(rows[1].fraction == 0.61)
        #expect(rows[1].detail.isEmpty)
    }

    @Test func rowsOmitTheWeekWithoutOne() {
        let usage = ClaudeUsage(session: UsageWindow(percent: 10))
        let model = DefaultMenuBarViewModel(
            workspace: makeWorkspace(usage: usage)
        )
        #expect(model.usageRows.map(\.id) == ["session"])
    }

    @Test func overLimitFollowsTheWorkspace() {
        let usage = ClaudeUsage(session: UsageWindow(percent: 85))
        let model = DefaultMenuBarViewModel(
            workspace: makeWorkspace(usage: usage)
        )
        #expect(model.isOverLimit)
        #expect(model.pausedText.isEmpty == false)
    }

    @Test func belowTheLimitIsNotPaused() {
        let usage = ClaudeUsage(session: UsageWindow(percent: 50))
        let model = DefaultMenuBarViewModel(
            workspace: makeWorkspace(usage: usage)
        )
        #expect(model.isOverLimit == false)
        #expect(model.pausedText.isEmpty)
    }

    @Test func toggleOverrideStartsAndEndsIt() {
        let workspace = makeWorkspace(
            usage: ClaudeUsage(session: UsageWindow(percent: 90))
        )
        let model = DefaultMenuBarViewModel(workspace: workspace)
        let before = model.overrideTitle
        model.toggleOverride()
        #expect(model.isOverrideActive)
        #expect(workspace.settings.usageOverrideUntil != nil)
        #expect(model.overrideTitle != before)
        model.toggleOverride()
        #expect(model.isOverrideActive == false)
        #expect(workspace.settings.usageOverrideUntil == nil)
        #expect(model.overrideTitle == before)
    }

    @Test func pausedTextClearsWhileOverridden() {
        let workspace = makeWorkspace(
            usage: ClaudeUsage(session: UsageWindow(percent: 90))
        )
        let model = DefaultMenuBarViewModel(workspace: workspace)
        #expect(model.pausedText.isEmpty == false)
        model.toggleOverride()
        #expect(model.isOverLimit == false)
        #expect(model.pausedText.isEmpty)
    }

    @Test func toggleOverridePersistsThroughTheStore() async throws {
        let store = MockSettingsStore()
        let workspace = makeWorkspace(
            usage: ClaudeUsage(session: UsageWindow(percent: 90))
        )
        let model = DefaultMenuBarViewModel(
            workspace: workspace,
            settingsStore: store
        )
        model.toggleOverride()
        for _ in 0..<50 {
            if await store.settings.usageOverrideUntil != nil { break }
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(await store.settings.usageOverrideUntil != nil)
    }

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
