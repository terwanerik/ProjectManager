import Foundation
import Testing
@testable import ProjectManager

struct PipelineEngineFeedbackTests {
    private typealias F = PipelineFixtures

    private func snapshot(
        _ feedback: [ProjectManager.Comment],
        issue: ProjectManager.Issue = F.issue(1, status: .inReview),
        runs: [AgentRun] = [],
        processed: Set<Int> = []
    ) -> PipelineSnapshot {
        F.snapshot(
            issues: [issue],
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
                    .convertToDraft(pullRequest: 5),
                    .setStatus(issue: 1, .inProgress),
                    .startAgent(
                        .code,
                        issue: 1,
                        task: .prFeedback(pullRequest: 5, commentIDs: [10])
                    ),
                    .markProcessed(commentID: 10)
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

    @Test func feedbackOnGreenDraftDoesNotMarkReady() {
        let snapshot = F.snapshot(
            issues: [F.issue(1, status: .inProgress)],
            pullRequests: [
                F.pullRequest(5, feedback: [F.comment(10, path: "A.swift")])
            ],
            workflowRuns: [
                F.workflowRun(1, .build),
                F.workflowRun(2, .test)
            ]
        )
        let actions = F.actions(snapshot)
        #expect(!actions.contains(.setReadyForReview(pullRequest: 5)))
        #expect(
            actions.contains(
                .startAgent(
                    .code,
                    issue: 1,
                    task: .prFeedback(pullRequest: 5, commentIDs: [10])
                )
            )
        )
    }
}
