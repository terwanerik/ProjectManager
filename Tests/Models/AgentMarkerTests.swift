import Foundation
import Testing
@testable import ProjectManager

@MainActor
struct AgentMarkerTests {
    @Test func stampThenParseRoundTrips() {
        let marker = AgentMarker(role: .code, runID: UUID())
        let body = marker.stamp("Opened a pull request")
        #expect(body.hasPrefix("🤖 Opened a pull request"))
        #expect(AgentMarker.parse(body) == marker)
    }

    @Test func plainCommentHasNoMarker() {
        #expect(AgentMarker.parse("Looks good to me") == nil)
    }

    @Test func findsMarkerInTheMiddle() {
        let id = UUID()
        let body = "before <!-- pm:agent=triage run=\(id.uuidString) --> after"
        #expect(AgentMarker.parse(body)?.role == .triage)
        #expect(AgentMarker.parse(body)?.runID == id)
    }

    @Test func invalidUUIDIsNil() {
        #expect(AgentMarker.parse("<!-- pm:agent=code run=nope -->") == nil)
    }

    @Test func commentExposesMarker() {
        let marker = AgentMarker(role: .build, runID: UUID())
        let comment = Comment(
            id: 1,
            issueNumber: 1,
            author: "me",
            body: marker.stamp("x"),
            createdAt: Date()
        )
        #expect(comment.marker == marker)
    }
}
