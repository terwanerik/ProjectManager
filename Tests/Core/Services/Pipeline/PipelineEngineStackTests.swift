import Foundation
import Testing
@testable import ProjectManager

struct PipelineEngineStackTests {
    private typealias F = PipelineFixtures

    private func settings(
        _ stacks: [IssueStack] = [IssueStack(name: "auth", issues: [1, 2])]
    ) -> RepositorySettings {
        var settings = RepositorySettings.defaults(for: F.repository.id)
        settings.stacks = stacks
        return settings
    }

    private func todo(_ number: Int, labels: [String] = []) -> ProjectManager.Issue {
        F.issue(number, status: .todo, labels: ["ready"] + labels)
    }

    @Test func childWaitsUntilTheParentHasAPullRequest() {
        let snapshot = F.snapshot(
            issues: [todo(2)],
            settings: settings()
        )
        // Only #2 is listed: its parent #1 is gone, so it may start.
        #expect(F.actions(snapshot).contains {
            if case .startAgent(.code, 2, _) = $0 { true } else { false }
        })
        let waiting = F.snapshot(
            issues: [F.issue(1, status: .inProgress), todo(2)],
            runs: [F.run(.code, .failed, issue: 1)],
            settings: settings()
        )
        let actions = F.actions(waiting)
        #expect(!actions.contains {
            if case .startAgent(.code, 2, _) = $0 { true } else { false }
        })
    }

    @Test func childStartsOnTheParentBranchOnceItHasAnOpenPullRequest() {
        let snapshot = F.snapshot(
            issues: [F.issue(1, status: .inReview), todo(2)],
            pullRequests: [F.pullRequest(10, issue: 1)],
            settings: settings()
        )
        #expect(
            F.actions(snapshot).contains(
                .startAgent(
                    .code,
                    issue: 2,
                    task: .code(
                        brief: nil,
                        commentID: nil,
                        baseBranch: "pm/issue-1"
                    )
                )
            )
        )
    }

    @Test func childOfAMergedParentStartsOnTheDefaultBranch() {
        let snapshot = F.snapshot(
            issues: [todo(2)],
            pullRequests: [F.pullRequest(10, issue: 1, state: .merged)],
            cleaned: [10],
            settings: settings()
        )
        #expect(
            F.actions(snapshot).contains(
                .startAgent(
                    .code,
                    issue: 2,
                    task: .code(brief: nil, commentID: nil, baseBranch: nil)
                )
            )
        )
    }

    @Test func childOfAClosedParentIsBlocked() {
        let snapshot = F.snapshot(
            issues: [todo(2)],
            pullRequests: [F.pullRequest(10, issue: 1, state: .closed)],
            settings: settings()
        )
        let actions = F.actions(snapshot)
        #expect(actions.contains(.addLabel(issue: 2, IssueLabel.blocked)))
        #expect(!actions.contains {
            if case .startAgent(.code, _, _) = $0 { true } else { false }
        })
    }

    @Test func mergedParentRetargetsItsChildBeforeCleanUp() {
        let snapshot = F.snapshot(
            issues: [F.issue(2, status: .inReview)],
            pullRequests: [
                F.pullRequest(10, issue: 1, state: .merged),
                F.pullRequest(
                    11,
                    issue: 2,
                    baseBranch: "pm/issue-1"
                )
            ],
            settings: settings()
        )
        let actions = F.actions(snapshot)
        #expect(actions.contains(.retarget(pullRequest: 11, base: "main")))
        #expect(!actions.contains {
            if case .cleanUp = $0 { true } else { false }
        })
    }

    @Test func mergedParentIsCleanedUpOnceNoPullRequestTargetsIt() {
        let snapshot = F.snapshot(
            issues: [F.issue(2, status: .inReview)],
            pullRequests: [
                F.pullRequest(10, issue: 1, state: .merged),
                F.pullRequest(11, issue: 2, baseBranch: "main")
            ],
            settings: settings()
        )
        let actions = F.actions(snapshot)
        #expect(actions.contains {
            if case .cleanUp = $0 { true } else { false }
        })
        #expect(!actions.contains {
            if case .retarget = $0 { true } else { false }
        })
    }

    @Test func queueOrderKeepsStackMembersTogether() {
        let stacks = [IssueStack(name: "auth", issues: [3, 1])]
        let issues = [1, 2, 3].map { todo($0) }
        let ordered = TodoQueue.ordered(issues, by: [1, 2, 3], stacks: stacks)
        #expect(ordered.map(\.number) == [3, 1, 2])
    }
}
