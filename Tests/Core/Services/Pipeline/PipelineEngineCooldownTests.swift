import Foundation
import Testing
@testable import ProjectManager

struct PipelineEngineCooldownTests {
    private typealias F = PipelineFixtures

    private func finished(age: TimeInterval, _ state: RunState) -> AgentRun {
        var run = F.run(.triage, state, issue: 9, age: age)
        run.endedAt = F.now.addingTimeInterval(-age)
        return run
    }

    @Test func onlyOneAgentStartsPerRepository() {
        let actions = F.actions(F.snapshot(issues: [F.issue(1), F.issue(2)]))
        #expect(actions == [.startAgent(.triage, issue: 1, task: .triageNew)])
    }

    @Test func anActiveRunBlocksOtherIssuesAndKeepsComments() {
        let actions = F.actions(
            F.snapshot(
                issues: [F.issue(1)],
                comments: [1: [F.comment(5)]],
                runs: [F.run(.code, .running, issue: 9)]
            )
        )
        #expect(actions.isEmpty)
    }

    @Test func nothingStartsDuringTheCooldownAfterASuccess() {
        let actions = F.actions(
            F.snapshot(
                issues: [F.issue(1)],
                runs: [finished(age: 60, .succeeded)],
                cooldown: 300
            )
        )
        #expect(actions.isEmpty)
    }

    @Test func cooldownHoldsBackAStalledIssue() {
        let actions = F.actions(
            F.snapshot(
                issues: [F.issue(1, status: .inProgress, labels: ["ready"])],
                runs: [finished(age: 60, .succeeded)],
                cooldown: 300
            )
        )
        #expect(actions.isEmpty)
    }

    @Test(arguments: [(400.0, RunState.succeeded), (60.0, RunState.failed)])
    func startsAfterTheCooldownOrAFailure(
        age: TimeInterval,
        state: RunState
    ) {
        let actions = F.actions(
            F.snapshot(
                issues: [F.issue(1)],
                runs: [finished(age: age, state)],
                cooldown: 300
            )
        )
        #expect(actions == [.startAgent(.triage, issue: 1, task: .triageNew)])
    }

    @Test func olderSettingsFilesDecodeWithoutACooldown() throws {
        let data = try JSONEncoder().encode(AppSettings(cooldownSeconds: 60))
        var json = try #require(
            try JSONSerialization.jsonObject(with: data) as? [String: Any]
        )
        json["cooldownSeconds"] = nil
        let old = try JSONSerialization.data(withJSONObject: json)
        let settings = try JSONDecoder().decode(AppSettings.self, from: old)
        #expect(settings.cooldownSeconds == 0)
    }
}
