import Foundation
import Testing
@testable import ProjectManager

struct PipelineEngineCommentTests {
    private typealias F = PipelineFixtures

    private func snapshot(
        _ comments: [ProjectManager.Comment],
        issue: ProjectManager.Issue = F.issue(
            1,
            status: .inReview,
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
                    )
                ]
        )
    }

    private var blockedIssue: ProjectManager.Issue {
        F.issue(1, status: .inReview, labels: ["ready", "blocked"])
    }

    @Test func humanCommentOnBlockedIssueRemovesTheLabelThenTriages() {
        #expect(
            F.actions(snapshot([F.comment(10)], issue: blockedIssue))
                == [
                    .removeLabel(issue: 1, "blocked"),
                    .startAgent(
                        .triage,
                        issue: 1,
                        task: .triageComment(commentID: 10)
                    )
                ]
        )
    }

    @Test func unblockedIssueGetsNoRemoveLabel() {
        let actions = F.actions(snapshot([F.comment(10)]))
        #expect(!actions.contains(.removeLabel(issue: 1, "blocked")))
    }

    @Test func agentOrStrangerCommentOnBlockedIssueIsOnlyMarked() {
        let marker = AgentMarker(role: .code, runID: UUID())
        let agent = F.comment(10, body: marker.stamp("Done"))
        let stranger = F.comment(11, author: "stranger")
        #expect(
            F.actions(snapshot([agent, stranger], issue: blockedIssue))
                == [
                    .markProcessed(commentID: 10),
                    .markProcessed(commentID: 11)
                ]
        )
    }

    @Test func busyBlockedIssueKeepsTheLabel() {
        let actions = F.actions(
            snapshot(
                [F.comment(10)],
                issue: blockedIssue,
                runs: [F.run(.code, .running)]
            )
        )
        #expect(!actions.contains(.removeLabel(issue: 1, "blocked")))
    }

    @Test func blockedIssueAtTheLimitKeepsTheLabel() {
        let runs = triageRuns(3, comment: 10)
        let actions = F.actions(
            snapshot([F.comment(10)], issue: blockedIssue, runs: runs)
        )
        #expect(!actions.contains(.removeLabel(issue: 1, "blocked")))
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

    // MARK: Comment limit

    private func triageRuns(
        _ count: Int,
        comment: Int
    ) -> [AgentRun] {
        (0..<count).map { _ in
            F.run(
                .triage,
                .failed,
                task: .triageComment(commentID: comment)
            )
        }
    }

    @Test func belowTheLimitTheCommentIsTriagedAgain() {
        let runs = triageRuns(2, comment: 10)
        #expect(
            F.actions(snapshot([F.comment(10)], runs: runs))
                == [
                    .startAgent(
                        .triage,
                        issue: 1,
                        task: .triageComment(commentID: 10)
                    )
                ]
        )
    }

    @Test func runsForOtherCommentsDoNotCount() {
        let runs = triageRuns(3, comment: 9)
        let actions = F.actions(snapshot([F.comment(10)], runs: runs))
        #expect(
            actions == [
                .startAgent(
                    .triage,
                    issue: 1,
                    task: .triageComment(commentID: 10)
                )
            ]
        )
    }

    @Test func atTheLimitTheIssueGetsACommentAndIsBlocked() {
        let runs = triageRuns(3, comment: 10)
        let actions = F.actions(snapshot([F.comment(10)], runs: runs))
        #expect(actions.count == 2)
        #expect(
            actions[0] == .comment(
                issue: 1,
                role: .triage,
                text: PipelineText.commentLimit(issue: 1)
            )
        )
        #expect(actions[1] == .addLabel(issue: 1, "blocked"))
    }

    @Test func blockedIssueAtTheLimitGetsNoSecondComment() {
        let issue = F.issue(
            1,
            status: .inReview,
            labels: ["ready", "blocked"]
        )
        let runs = triageRuns(3, comment: 10)
        let actions = F.actions(
            snapshot([F.comment(10)], issue: issue, runs: runs)
        )
        #expect(actions.isEmpty)
    }

    @Test func newerCommentReplacesTheOneAtTheLimit() {
        let runs = triageRuns(3, comment: 10)
        let actions = F.actions(
            snapshot([F.comment(10), F.comment(11)], runs: runs)
        )
        #expect(
            actions == [
                .markProcessed(commentID: 10),
                .startAgent(
                    .triage,
                    issue: 1,
                    task: .triageComment(commentID: 11)
                )
            ]
        )
    }
}
