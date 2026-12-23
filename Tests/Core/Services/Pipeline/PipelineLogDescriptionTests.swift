import Foundation
import Testing
@testable import ProjectManager

struct PipelineLogDescriptionTests {
    @Test func codeTaskNeverIncludesBrief() {
        let task = AgentTask.code(brief: "secret plan", commentID: 4)
        #expect(task.logDescription == "code(brief: 11 chars, comment: 4)")
        #expect(
            AgentTask.code(brief: nil, commentID: nil).logDescription
                == "code(brief: none, comment: none)"
        )
    }

    @Test func startAgentDescription() {
        let action = PipelineAction.startAgent(
            .triage,
            issue: 5,
            task: .triageNew
        )
        #expect(action.logDescription == "startAgent(triage, #5, triageNew)")
    }

    @Test func cleanUpShortensHead() {
        let action = PipelineAction.cleanUp(
            issue: 5,
            pullRequest: 7,
            branch: "pm/issue-5",
            mergedHead: "abcdef1234"
        )
        #expect(
            action.logDescription
                == "cleanUp(#5, pr: 7, branch: pm/issue-5, head: abcdef1)"
        )
    }

    @Test func snapshotDescribesIssuesAndRuns() {
        let run = PipelineFixtures.run(.triage, .running, issue: 5)
        let snapshot = PipelineFixtures.snapshot(
            issues: [PipelineFixtures.issue(5)],
            runs: [run]
        )
        let text = snapshot.logDescription
        #expect(text.hasPrefix("repo="))
        #expect(text.contains("#5 status="))
        #expect(text.contains("run \(run.id.uuidString)"))
    }
}
