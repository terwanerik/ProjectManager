import Foundation
import Testing
@testable import ProjectManager

@MainActor
struct IssueTests {
    private func issue(body: String) -> ProjectManager.Issue {
        ProjectManager.Issue(
            number: 1,
            nodeID: "n",
            repositoryID: "o/r",
            title: "t",
            body: body,
            author: "me",
            status: .backlog,
            labels: [],
            assignees: [],
            updatedAt: Date(timeIntervalSince1970: 0)
        )
    }

    @Test func filingAgentFromStampedBody() {
        let marker = AgentMarker(role: .triage, runID: UUID())
        let body = marker.stamp("Text\n\nFiled by Triage from #7")
        #expect(issue(body: body).filingAgent == .triage)
        #expect(issue(body: body).marker == marker)
    }

    @Test func filingAgentFromLegacyTrailingLine() {
        let body = "Text\n\nFiled by Code from #7\n\n"
        #expect(issue(body: body).filingAgent == .code)
    }

    @Test func plainBodyHasNoFilingAgent() {
        #expect(issue(body: "Just a bug").filingAgent == nil)
        #expect(issue(body: "").filingAgent == nil)
    }

    @Test func proseInTheMiddleIsIgnored() {
        let body = "Filed by Code from #7 is how it used to read\nMore"
        #expect(issue(body: body).filingAgent == nil)
        #expect(issue(body: "Filed by you").filingAgent == nil)
        #expect(issue(body: "Filed by Nobody from #7").filingAgent == nil)
    }
}
