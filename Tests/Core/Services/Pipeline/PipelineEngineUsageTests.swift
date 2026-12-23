import Foundation
import Testing
@testable import ProjectManager

struct PipelineEngineUsageTests {
    private typealias F = PipelineFixtures

    @Test func usageBlockedStartsNoTriage() {
        let actions = F.actions(
            F.snapshot(issues: [F.issue(1)], usageBlocked: true)
        )
        #expect(actions.isEmpty)
    }

    @Test func usageBlockedStartsNoCode() {
        let issue = F.issue(1, status: .todo, labels: ["ready"])
        let actions = F.actions(
            F.snapshot(issues: [issue], usageBlocked: true)
        )
        #expect(actions.isEmpty)
    }

    @Test func notBlockedStillStartsTriage() {
        let actions = F.actions(F.snapshot(issues: [F.issue(1)]))
        #expect(actions == [.startAgent(.triage, issue: 1, task: .triageNew)])
    }

    @Test func usageBlockedStillCleansUpMergedPullRequests() {
        let actions = F.actions(
            F.snapshot(
                pullRequests: [F.pullRequest(5, state: .merged)],
                usageBlocked: true
            )
        )
        #expect(
            actions == [
                .cleanUp(
                    issue: 1,
                    pullRequest: 5,
                    branch: "pm/issue-1",
                    mergedHead: "sha1"
                )
            ]
        )
    }

    @Test func usageBlockedStillStopsTimedOutRuns() {
        let stale = F.run(.code, .running, issue: 9, age: 241 * 60)
        let actions = F.actions(
            F.snapshot(runs: [stale], usageBlocked: true)
        )
        #expect(actions == [.stopRun(stale.id)])
    }
}
