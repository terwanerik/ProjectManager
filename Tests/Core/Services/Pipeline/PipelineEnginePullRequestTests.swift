import Foundation
import Testing
@testable import ProjectManager

struct PipelineEnginePullRequestTests {
    private typealias F = PipelineFixtures

    private func actions(
        isDraft: Bool,
        files: [String] = ["Sources/A.swift"]
    ) -> [PipelineAction] {
        F.actions(
            F.snapshot(
                issues: [F.issue(1, status: .inReview, labels: ["ready"])],
                pullRequests: [
                    F.pullRequest(5, isDraft: isDraft, files: files)
                ]
            )
        )
    }

    @Test func draftWithoutFeedbackIsLeftAlone() {
        #expect(actions(isDraft: true).isEmpty)
    }

    @Test func readyPullRequestWithoutFeedbackIsLeftAlone() {
        #expect(actions(isDraft: false).isEmpty)
    }

    @Test func workflowChangesNeedNoApproval() {
        #expect(
            actions(isDraft: true, files: [".github/workflows/ci.yml"])
                .isEmpty
        )
    }
}
