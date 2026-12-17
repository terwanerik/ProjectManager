import Foundation
import Testing
@testable import ProjectManager

struct StageMarkerTests {
    private func entries(_ texts: [String]) -> [LogEntry] {
        texts.enumerated().map {
            LogEntry(
                id: $0.offset,
                date: nil,
                kind: .assistant,
                text: $0.element
            )
        }
    }

    @Test func findsTheMarker() {
        let log = entries(["working", "PM-STAGE: build running"])
        #expect(StageMarker.state(for: .build, in: log) == .running)
    }

    @Test func lastMarkerWins() {
        let log = entries([
            "PM-STAGE: build running",
            "PM-STAGE: build failed",
            "text\nPM-STAGE: build running\nPM-STAGE: build passed",
            "later chatter"
        ])
        #expect(StageMarker.state(for: .build, in: log) == .done)
    }

    @Test func mapsFailed() {
        let log = entries(["PM-STAGE: test failed"])
        #expect(StageMarker.state(for: .test, in: log) == .failed)
    }

    @Test func noMarkerGivesNil() {
        #expect(StageMarker.state(for: .build, in: entries(["hi"])) == nil)
        #expect(StageMarker.state(for: .build, in: []) == nil)
    }

    @Test func otherRoleIsIgnored() {
        let log = entries(["PM-STAGE: test passed"])
        #expect(StageMarker.state(for: .build, in: log) == nil)
    }
}
