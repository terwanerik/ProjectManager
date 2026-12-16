import Foundation
import Testing
@testable import ProjectManager

struct PipelineEnginePullRequestTests {
    private typealias F = PipelineFixtures

    private var issue: ProjectManager.Issue {
        F.issue(1, status: .inProgress, labels: ["ready"])
    }

    private func snapshot(
        pullRequest: PullRequest = F.pullRequest(5),
        issue: ProjectManager.Issue? = nil,
        runs: [AgentRun] = [],
        workflowRuns: [WorkflowRun] = [],
        settings: RepositorySettings = .defaults(for: F.repository.id)
    ) -> PipelineSnapshot {
        F.snapshot(
            issues: [issue ?? self.issue],
            pullRequests: [pullRequest],
            runs: runs,
            workflowRuns: workflowRuns,
            settings: settings
        )
    }

    // MARK: Build and Test

    @Test func draftWithoutBuildDispatchesBuild() {
        #expect(
            F.actions(snapshot()) == [.dispatchWorkflow(.build, pullRequest: 5)]
        )
    }

    @Test func buildForOtherShaDoesNotCount() {
        let old = F.workflowRun(1, .build, sha: "old")
        #expect(
            F.actions(snapshot(workflowRuns: [old]))
                == [.dispatchWorkflow(.build, pullRequest: 5)]
        )
    }

    @Test func buildForOtherPullRequestDoesNotCount() {
        let other = F.workflowRun(1, .build, pullRequest: 9)
        #expect(
            F.actions(snapshot(workflowRuns: [other]))
                == [.dispatchWorkflow(.build, pullRequest: 5)]
        )
    }

    @Test func runningBuildIsLeftAlone() {
        let running = F.workflowRun(
            1,
            .build,
            status: .inProgress,
            conclusion: nil
        )
        #expect(F.actions(snapshot(workflowRuns: [running])).isEmpty)
    }

    @Test func successfulBuildDispatchesTest() {
        let build = F.workflowRun(1, .build, pullRequest: 5)
        #expect(
            F.actions(snapshot(workflowRuns: [build]))
                == [.dispatchWorkflow(.test, pullRequest: 5)]
        )
    }

    @Test func noDispatchWhileCodeIsRunning() {
        #expect(
            F.actions(snapshot(runs: [F.run(.code, .running)])).isEmpty
        )
    }

    @Test func nonDraftPullRequestIsLeftAlone() {
        let pullRequest = F.pullRequest(5, isDraft: false)
        #expect(F.actions(snapshot(pullRequest: pullRequest)).isEmpty)
    }

    // MARK: Workflow approval

    private let risky = F.pullRequest(
        5,
        files: ["Sources/A.swift", ".github/workflows/ci.yml"]
    )

    @Test func workflowChangeWaitsForApproval() {
        let actions = F.actions(snapshot(pullRequest: risky))
        #expect(actions.count == 2)
        guard case .askUser(let question) = actions[0] else {
            Testing.Issue.record("Expected a question")
            return
        }
        #expect(question.kind == .approval(prNumber: 5, sha: "sha1"))
        #expect(actions[1] == .addLabel(issue: 1, "blocked"))
    }

    @Test func blockedIssueIsNotAskedAgain() {
        let blocked = F.issue(1, status: .inProgress, labels: ["blocked"])
        #expect(
            F.actions(snapshot(pullRequest: risky, issue: blocked)).isEmpty
        )
    }

    @Test func approvedChangeProceeds() {
        var settings = RepositorySettings.defaults(for: F.repository.id)
        settings.approvedChanges = ["5@sha1"]
        let blocked = F.issue(1, status: .inProgress, labels: ["blocked"])
        #expect(
            F.actions(
                snapshot(
                    pullRequest: risky,
                    issue: blocked,
                    settings: settings
                )
            ) == [
                .removeLabel(issue: 1, "blocked"),
                .dispatchWorkflow(.build, pullRequest: 5)
            ]
        )
    }

    @Test func approvalForOldShaDoesNotCount() {
        var settings = RepositorySettings.defaults(for: F.repository.id)
        settings.approvedChanges = ["5@older"]
        let actions = F.actions(
            snapshot(pullRequest: risky, settings: settings)
        )
        #expect(actions.count == 2)
    }

    @Test func approvalCanBeTurnedOff() {
        var settings = RepositorySettings.defaults(for: F.repository.id)
        settings.requireWorkflowApproval = false
        #expect(
            F.actions(snapshot(pullRequest: risky, settings: settings))
                == [.dispatchWorkflow(.build, pullRequest: 5)]
        )
    }

    // MARK: Failures

    private var failedBuild: WorkflowRun {
        F.workflowRun(7, .build, conclusion: .failure, age: 100)
    }

    @Test func failureGoesToTriage() {
        #expect(
            F.actions(snapshot(workflowRuns: [failedBuild]))
                == [
                    .startAgent(
                        .triage,
                        issue: 1,
                        task: .triageFailure(workflowRunID: 7)
                    )
                ]
        )
    }

    @Test func handledFailureIsNotTriagedAgain() {
        let triage = F.run(.triage, .succeeded, age: 50)
        #expect(
            F.actions(
                snapshot(runs: [triage], workflowRuns: [failedBuild])
            ).isEmpty
        )
    }

    @Test func failureAtAttemptLimitAsksTheUser() {
        let attempts = (0..<3).map { _ in F.run(.code, .succeeded, age: 500) }
        let actions = F.actions(
            snapshot(runs: attempts, workflowRuns: [failedBuild])
        )
        #expect(actions.count == 2)
        #expect(actions[1] == .addLabel(issue: 1, "blocked"))
    }

    // MARK: Ready for review

    @Test func passingChecksMarkReady() {
        let runs = [
            F.workflowRun(1, .build),
            F.workflowRun(2, .test)
        ]
        #expect(
            F.actions(snapshot(workflowRuns: runs))
                == [.setReadyForReview(pullRequest: 5)]
        )
    }

    @Test func testForOtherShaDoesNotMarkReady() {
        let runs = [
            F.workflowRun(1, .build),
            F.workflowRun(2, .test, sha: "old")
        ]
        #expect(
            F.actions(snapshot(workflowRuns: runs))
                == [.dispatchWorkflow(.test, pullRequest: 5)]
        )
    }
}
