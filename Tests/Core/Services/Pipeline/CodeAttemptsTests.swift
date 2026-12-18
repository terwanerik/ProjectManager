import Foundation
import Testing
@testable import ProjectManager

struct CodeAttemptsTests {
    private typealias F = PipelineFixtures

    private func count(
        runs: [AgentRun],
        comments: [ProjectManager.Comment] = [],
        feedback: [ProjectManager.Comment] = [],
        allowed: Set<String> = ["me"]
    ) -> Int {
        CodeAttempts.count(
            runs: runs,
            issue: 1,
            comments: comments,
            feedback: feedback,
            allowedUsers: allowed
        )
    }

    private var runs: [AgentRun] {
        [
            F.run(.code, .succeeded, age: 100),
            F.run(.code, .failed, age: 50)
        ]
    }

    @Test func withoutInputEveryCodeRunCounts() {
        #expect(count(runs: runs) == 2)
    }

    @Test func newerCommentResetsTheCount() {
        // Comment 10 is created 10 seconds after `F.now`.
        #expect(count(runs: runs, comments: [F.comment(10)]) == 0)
    }

    @Test func newerFeedbackResetsTheCount() {
        #expect(count(runs: runs, feedback: [F.comment(10)]) == 0)
    }

    @Test func runsAfterTheInputCountAgain() {
        let later = runs + [F.run(.code, .failed, age: -100)]
        #expect(count(runs: later, comments: [F.comment(10)]) == 1)
    }

    @Test func agentAndStrangerCommentsAreIgnored() {
        let marker = AgentMarker(role: .code, runID: UUID())
        let comments = [
            F.comment(10, body: marker.stamp("Done")),
            F.comment(11, author: "stranger")
        ]
        #expect(count(runs: runs, comments: comments) == 2)
    }

    @Test func otherIssuesAndRolesAreIgnored() {
        let others = [
            F.run(.code, .failed, issue: 2),
            F.run(.triage, .failed)
        ]
        #expect(count(runs: others) == 0)
    }

    @Test func authorCaseDoesNotMatter() {
        let comment = F.comment(10, author: "ME")
        #expect(count(runs: runs, comments: [comment]) == 0)
        #expect(count(runs: runs, comments: [comment], allowed: ["Me"]) == 0)
    }
}
