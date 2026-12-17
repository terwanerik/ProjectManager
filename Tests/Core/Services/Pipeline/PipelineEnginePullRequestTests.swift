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

    private let cleanUp = PipelineAction.cleanUp(
        issue: 1,
        pullRequest: 5,
        branch: "pm/issue-1",
        mergedHead: "sha1"
    )

    private func cleanUpActions(
        state: PullRequestState = .merged,
        isPaused: Bool = false,
        cleaned: Set<Int> = [],
        runs: [AgentRun] = []
    ) -> [PipelineAction] {
        var settings = RepositorySettings.defaults(for: F.repository.id)
        settings.isPaused = isPaused
        return F.actions(
            F.snapshot(
                pullRequests: [F.pullRequest(5, state: state)],
                runs: runs,
                cleaned: cleaned,
                settings: settings
            )
        )
    }

    @Test func mergedPullRequestIsCleanedUp() {
        #expect(cleanUpActions() == [cleanUp])
    }

    @Test func mergedPullRequestIsCleanedUpWhilePaused() {
        #expect(cleanUpActions(isPaused: true) == [cleanUp])
    }

    @Test(arguments: [PullRequestState.open, .closed])
    func unmergedPullRequestIsNotCleanedUp(state: PullRequestState) {
        #expect(cleanUpActions(state: state).isEmpty)
    }

    @Test func cleanedPullRequestIsNotCleanedUpAgain() {
        #expect(cleanUpActions(cleaned: [5]).isEmpty)
    }

    @Test func activeRunOnTheIssueDelaysCleanup() {
        #expect(cleanUpActions(runs: [F.run(.code, .running)]).isEmpty)
    }
}
