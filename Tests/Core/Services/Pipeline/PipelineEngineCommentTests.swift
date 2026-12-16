import Foundation
import Testing
@testable import ProjectManager

struct PipelineEngineCommentTests {
    private typealias F = PipelineFixtures

    private func snapshot(
        _ comments: [ProjectManager.Comment],
        issue: ProjectManager.Issue = F.issue(
            1,
            status: .inProgress,
            labels: ["ready"]
        ),
        runs: [AgentRun] = [],
        processed: Set<Int> = []
    ) -> PipelineSnapshot {
        F.snapshot(
            issues: [issue],
            comments: [1: comments],
            runs: runs,
            processed: processed
        )
    }

    @Test func newCommentFromAllowedUserGoesToTriage() {
        #expect(
            F.actions(snapshot([F.comment(10)]))
                == [
                    .startAgent(
                        .triage,
                        issue: 1,
                        task: .triageComment(commentID: 10)
                    ),
                    .markProcessed(commentID: 10)
                ]
        )
    }

    @Test func commentFromOthersIsOnlyMarked() {
        let stranger = F.comment(10, author: "stranger")
        #expect(
            F.actions(snapshot([stranger]))
                == [.markProcessed(commentID: 10)]
        )
    }

    @Test func agentCommentNeverStartsARun() {
        let marker = AgentMarker(role: .code, runID: UUID())
        let comment = F.comment(10, body: marker.stamp("Done"))
        #expect(
            F.actions(snapshot([comment]))
                == [.markProcessed(commentID: 10)]
        )
    }

    @Test func robotPrefixedCommentWithoutMarkerIsAnAgentComment() {
        let comment = F.comment(10, body: "  🤖 Done, no marker")
        #expect(
            F.actions(snapshot([comment]))
                == [.markProcessed(commentID: 10)]
        )
    }

    @Test func processedCommentIsSkipped() {
        #expect(
            F.actions(snapshot([F.comment(10)], processed: [10])).isEmpty
        )
    }

    @Test func busyIssueKeepsTheCommentForLater() {
        let runs = [F.run(.code, .running)]
        #expect(F.actions(snapshot([F.comment(10)], runs: runs)).isEmpty)
    }

    @Test func onlyOneRunStartsPerIssue() {
        let actions = F.actions(snapshot([F.comment(10), F.comment(11)]))
        let starts = actions.filter {
            if case .startAgent = $0 { true } else { false }
        }
        #expect(starts.count == 1)
        #expect(!actions.contains(.markProcessed(commentID: 11)))
    }

    @Test func commentOnClosedIssueIsOnlyMarked() {
        let done = F.issue(1, status: .done)
        #expect(
            F.actions(snapshot([F.comment(10)], issue: done))
                == [.markProcessed(commentID: 10)]
        )
    }
}
