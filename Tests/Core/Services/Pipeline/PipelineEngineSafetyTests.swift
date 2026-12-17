import Foundation
import Testing
@testable import ProjectManager

struct PipelineEngineSafetyTests {
    private typealias F = PipelineFixtures

    private static let limit = TimeInterval(
        RepositorySettings.defaults(for: PipelineFixtures.repository.id)
            .timeLimitMinutes * 60
    )

    @Test func runPastTheTimeLimitIsStopped() {
        let old = F.run(.code, .running, age: Self.limit + 60)
        let fresh = F.run(.test, .running, issue: 2, age: Self.limit - 60)
        let actions = F.actions(F.snapshot(runs: [old, fresh]))
        #expect(actions == [.stopRun(old.id)])
    }

    @Test func resumedRunGetsAFreshTimeWindow() {
        var run = F.run(.code, .running, age: Self.limit + 3600)
        run.resumedAt = F.now.addingTimeInterval(-60)
        #expect(F.actions(F.snapshot(runs: [run])).isEmpty)
    }

    @Test func resumedRunPastTheTimeLimitIsStopped() {
        var run = F.run(.code, .running, age: 2 * Self.limit)
        run.resumedAt = F.now.addingTimeInterval(-Self.limit - 60)
        #expect(F.actions(F.snapshot(runs: [run])) == [.stopRun(run.id)])
    }

    @Test func finishedRunsAreNeverStopped() {
        let old = F.run(.code, .succeeded, age: 5 * 3600)
        #expect(F.actions(F.snapshot(runs: [old])).isEmpty)
    }

    @Test func timedOutIssueDoesNotGetASecondRun() {
        let old = F.run(.triage, .running, age: Self.limit + 3600)
        let snapshot = F.snapshot(issues: [F.issue(1)], runs: [old])
        #expect(F.actions(snapshot) == [.stopRun(old.id)])
    }

    @Test func pausedOnlyStopsRuns() {
        var settings = RepositorySettings.defaults(for: F.repository.id)
        settings.isPaused = true
        let old = F.run(.code, .running, issue: 9, age: Self.limit + 3600)
        let snapshot = F.snapshot(
            issues: [
                F.issue(1),
                F.issue(2, status: .todo, labels: ["ready"])
            ],
            comments: [1: [F.comment(10)]],
            pullRequests: [F.pullRequest(5)],
            runs: [old],
            settings: settings
        )
        #expect(F.actions(snapshot) == [.stopRun(old.id)])
    }

    @Test func otherRepositoriesRunsAreIgnored() {
        let foreign = AgentRun(
            id: UUID(),
            repositoryID: "x/y",
            issueNumber: 1,
            role: .code,
            model: .opus,
            state: .running,
            sessionID: UUID(),
            attempt: 1,
            startedAt: F.now,
            summary: ""
        )
        let snapshot = F.snapshot(
            issues: [F.issue(1, status: .todo, labels: ["ready"])],
            runs: [foreign]
        )
        #expect(F.actions(snapshot).count == 2)
    }
}
