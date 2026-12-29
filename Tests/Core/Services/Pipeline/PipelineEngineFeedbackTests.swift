import Foundation
import Testing
@testable import ProjectManager

struct PipelineEngineFeedbackTests {
    private typealias F = PipelineFixtures

    private func snapshot(
        _ feedback: [ProjectManager.Comment],
        issue: ProjectManager.Issue = F.issue(1, status: .inReview),
        comments: [ProjectManager.Comment] = [],
        runs: [AgentRun] = [],
        processed: Set<Int> = []
    ) -> PipelineSnapshot {
        F.snapshot(
            issues: [issue],
            comments: [1: comments],
            pullRequests: [
                F.pullRequest(5, isDraft: false, feedback: feedback)
            ],
            runs: runs,
            processed: processed
        )
    }

    @Test func humanFeedbackOnReadyPullRequestStartsCode() {
        let item = F.comment(10, path: "A.swift")
        #expect(
            F.actions(snapshot([item]))
                == [
                    .setStatus(issue: 1, .inProgress),
                    .startAgent(
                        .code,
                        issue: 1,
                        task: .prFeedback(
                            pullRequest: 5,
                            baseBranch: "main",
                            commentIDs: [10]
                        )
                    )
                ]
        )
    }

    private var blockedIssue: ProjectManager.Issue {
        F.issue(1, status: .inReview, labels: ["blocked"])
    }

    @Test func humanFeedbackOnBlockedIssueRemovesTheLabelThenCodes() {
        let item = F.comment(10, path: "A.swift")
        #expect(
            F.actions(snapshot([item], issue: blockedIssue))
                == [
                    .removeLabel(issue: 1, "blocked"),
                    .setStatus(issue: 1, .inProgress),
                    .startAgent(
                        .code,
                        issue: 1,
                        task: .prFeedback(
                            pullRequest: 5,
                            baseBranch: "main",
                            commentIDs: [10]
                        )
                    )
                ]
        )
    }

    @Test func agentFeedbackOnBlockedIssueStartsNothing() {
        let marker = AgentMarker(role: .code, runID: UUID())
        let item = F.comment(10, body: marker.stamp("Done"), path: "A.swift")
        #expect(
            F.actions(snapshot([item], issue: blockedIssue))
                == [.markProcessed(commentID: 10)]
        )
    }

    @Test func blockedIssueAtTheAttemptLimitKeepsTheLabel() {
        let runs = (0..<3).map { _ in F.run(.code, .failed, age: -100) }
        let actions = F.actions(
            snapshot(
                [F.comment(10, path: "A.swift")],
                issue: blockedIssue,
                runs: runs
            )
        )
        #expect(actions.isEmpty)
    }

    @Test func olderCodeRunsDoNotStopNewFeedback() {
        let runs = (0..<3).map { _ in F.run(.code, .succeeded, age: 1000) }
        let actions = F.actions(
            snapshot([F.comment(10, path: "A.swift")], runs: runs)
        )
        #expect(
            actions.contains(
                .startAgent(
                    .code,
                    issue: 1,
                    task: .prFeedback(
                        pullRequest: 5,
                        baseBranch: "main",
                        commentIDs: [10]
                    )
                )
            )
        )
    }

    @Test func failedRunsAfterTheFeedbackCommentAndBlock() {
        let runs = (0..<3).map { _ in F.run(.code, .failed, age: -100) }
        let actions = F.actions(
            snapshot([F.comment(10, path: "A.swift")], runs: runs)
        )
        #expect(actions.count == 2)
        #expect(
            actions[0] == .comment(
                issue: 1,
                role: .code,
                text: PipelineText.attemptLimit(issue: 1)
            )
        )
        #expect(actions[1] == .addLabel(issue: 1, "blocked"))
    }

    @Test func pendingIssueCommentGoesToTriageBeforeTheFeedback() {
        let actions = F.actions(
            snapshot(
                [F.comment(10, path: "A.swift")],
                comments: [F.comment(11)]
            )
        )
        #expect(
            actions == [
                .startAgent(
                    .triage,
                    issue: 1,
                    task: .triageComment(commentID: 11)
                )
            ]
        )
    }

    @Test func agentAndStrangerFeedbackIsOnlyMarked() {
        let marker = AgentMarker(role: .code, runID: UUID())
        let items = [
            F.comment(10, body: marker.stamp("Done")),
            F.comment(11, author: "stranger")
        ]
        #expect(
            F.actions(snapshot(items))
                == [
                    .markProcessed(commentID: 10),
                    .markProcessed(commentID: 11)
                ]
        )
    }

    @Test func busyIssueLeavesFeedbackPending() {
        let actions = F.actions(
            snapshot(
                [F.comment(10)],
                runs: [F.run(.code, .running)]
            )
        )
        #expect(actions.isEmpty)
    }

    @Test func processedFeedbackIsIgnored() {
        #expect(
            F.actions(snapshot([F.comment(10)], processed: [10])).isEmpty
        )
    }

    @Test func feedbackOnAnotherBranchGivesNoActions() {
        let actions = F.actions(
            F.snapshot(
                issues: [F.issue(1, status: .inReview)],
                pullRequests: [
                    F.pullRequest(
                        5,
                        isDraft: false,
                        headBranch: "feature/x",
                        feedback: [F.comment(10, path: "A.swift")]
                    )
                ]
            )
        )
        #expect(actions.isEmpty)
    }

    @Test func feedbackOnAForkNamedLikeOursGivesNoActions() {
        let actions = F.actions(
            F.snapshot(
                issues: [F.issue(1, status: .inReview)],
                pullRequests: [
                    F.pullRequest(
                        5,
                        isDraft: false,
                        isFromFork: true,
                        feedback: [F.comment(10, path: "A.swift")]
                    )
                ]
            )
        )
        #expect(actions.isEmpty)
    }

    @Test func feedbackTaskCarriesTheBaseBranch() {
        let actions = F.actions(
            F.snapshot(
                issues: [F.issue(1, status: .inReview)],
                pullRequests: [
                    F.pullRequest(
                        5,
                        isDraft: false,
                        baseBranch: "develop",
                        feedback: [F.comment(10, path: "A.swift")]
                    )
                ]
            )
        )
        #expect(
            actions.contains(
                .startAgent(
                    .code,
                    issue: 1,
                    task: .prFeedback(
                        pullRequest: 5,
                        baseBranch: "develop",
                        commentIDs: [10]
                    )
                )
            )
        )
    }
}
