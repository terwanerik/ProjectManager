import Foundation
import Testing
@testable import ProjectManager

@MainActor
struct UsagePollerTests {
    nonisolated private static let current = Date(
        timeIntervalSince1970: 1_000_000
    )

    private struct Rig {
        let poller: UsagePoller
        let workspace: Workspace
        let service: MockUsageService
        let store: MockSettingsStore
    }

    private func usage(_ percent: Int) -> ClaudeUsage {
        ClaudeUsage(session: UsageWindow(percent: percent))
    }

    private func rig(
        usage: ClaudeUsage? = nil,
        error: UsageError? = nil,
        overrideUntil: Date? = nil,
        startPercent: Int? = nil
    ) -> Rig {
        let workspace = Workspace()
        workspace.settings.usageOverrideUntil = overrideUntil
        workspace.settings.usageOverrideStartPercent = startPercent
        let service = MockUsageService(usage: usage, error: error)
        let store = MockSettingsStore(settings: workspace.settings)
        let poller = UsagePoller(
            workspace: workspace,
            service: service,
            settingsStore: store,
            now: { UsagePollerTests.current },
            sleep: { _ in }
        )
        return Rig(
            poller: poller,
            workspace: workspace,
            service: service,
            store: store
        )
    }

    @Test func pollWritesTheUsage() async {
        let rig = rig(usage: usage(40))
        await rig.poller.poll()
        #expect(rig.workspace.usage == usage(40))
    }

    @Test func unavailableClearsTheUsage() async {
        let rig = rig(error: .unavailable)
        rig.workspace.usage = usage(40)
        await rig.poller.poll()
        #expect(rig.workspace.usage == nil)
    }

    @Test func fetchErrorKeepsTheLastValue() async {
        let rig = rig(error: .process("boom"))
        rig.workspace.usage = usage(40)
        await rig.poller.poll()
        #expect(rig.workspace.usage == usage(40))
    }

    @Test func expiredOverrideIsClearedAndSaved() async {
        let rig = rig(
            usage: usage(90),
            overrideUntil: Self.current.addingTimeInterval(-60),
            startPercent: 85
        )
        await rig.poller.poll()
        #expect(rig.workspace.settings.usageOverrideUntil == nil)
        #expect(rig.workspace.settings.usageOverrideStartPercent == nil)
        #expect(await rig.store.calls == ["save"])
        #expect(await rig.store.settings.usageOverrideUntil == nil)
    }

    @Test func droppedPercentClearsTheOverride() async {
        let rig = rig(
            usage: usage(10),
            overrideUntil: Self.current.addingTimeInterval(3600),
            startPercent: 85
        )
        await rig.poller.poll()
        #expect(rig.workspace.settings.usageOverrideUntil == nil)
        #expect(await rig.store.calls == ["save"])
    }

    @Test func activeOverrideStays() async {
        let until = Self.current.addingTimeInterval(3600)
        let rig = rig(
            usage: usage(95),
            overrideUntil: until,
            startPercent: 85
        )
        await rig.poller.poll()
        #expect(rig.workspace.settings.usageOverrideUntil == until)
        #expect(rig.workspace.settings.usageOverrideStartPercent == 85)
        #expect(await rig.store.calls.isEmpty)
    }

    @Test func distantFutureOverrideStays() async {
        let rig = rig(
            usage: usage(95),
            overrideUntil: .distantFuture,
            startPercent: 85
        )
        await rig.poller.poll()
        #expect(rig.workspace.settings.usageOverrideUntil == .distantFuture)
        #expect(await rig.store.calls.isEmpty)
    }
}
