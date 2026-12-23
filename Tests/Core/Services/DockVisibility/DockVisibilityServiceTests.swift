import AppKit
import Testing

@testable import ProjectManager

@MainActor
struct DockVisibilityServiceTests {
    private final class Recorder {
        var policies: [NSApplication.ActivationPolicy] = []
        var activations = 0
    }

    private func makeService(
        _ recorder: Recorder
    ) -> DefaultDockVisibilityService {
        DefaultDockVisibilityService(
            setPolicy: { recorder.policies.append($0) },
            activate: { recorder.activations += 1 }
        )
    }

    @Test func policyFollowsWindowCount() {
        #expect(DefaultDockVisibilityService.policy(openWindows: 0) == .accessory)
        #expect(DefaultDockVisibilityService.policy(openWindows: 1) == .regular)
        #expect(DefaultDockVisibilityService.policy(openWindows: 3) == .regular)
    }

    @Test func firstAppearShowsDock() {
        let recorder = Recorder()
        let service = makeService(recorder)
        service.windowAppeared("a")
        #expect(recorder.policies == [.regular])
        #expect(service.openWindowCount == 1)
    }

    @Test func lastDisappearHidesDock() {
        let recorder = Recorder()
        let service = makeService(recorder)
        service.windowAppeared("a")
        service.windowDisappeared("a")
        #expect(recorder.policies == [.regular, .accessory])
        #expect(service.openWindowCount == 0)
    }

    @Test func staysRegularWhileAnotherWindowIsOpen() {
        let recorder = Recorder()
        let service = makeService(recorder)
        service.windowAppeared("a")
        service.windowAppeared("b")
        service.windowDisappeared("a")
        #expect(recorder.policies == [.regular])
        #expect(service.openWindowCount == 1)
    }

    @Test func duplicateCallsDoNotMiscount() {
        let recorder = Recorder()
        let service = makeService(recorder)
        service.windowAppeared("a")
        service.windowAppeared("a")
        #expect(service.openWindowCount == 1)
        service.windowDisappeared("a")
        service.windowDisappeared("a")
        #expect(service.openWindowCount == 0)
        #expect(recorder.policies == [.regular, .accessory])
    }

    @Test func unknownDisappearIsIgnored() {
        let recorder = Recorder()
        let service = makeService(recorder)
        service.windowDisappeared("a")
        #expect(recorder.policies.isEmpty)
    }

    @Test func activateSetsRegularWithoutWindows() {
        let recorder = Recorder()
        let service = makeService(recorder)
        service.activateForWindow()
        #expect(recorder.policies == [.regular])
        #expect(recorder.activations == 1)
        #expect(service.openWindowCount == 0)
    }
}
