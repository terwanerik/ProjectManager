import Foundation
import Testing
@testable import ProjectManager

struct PipelineEngineConflictTests {
    private typealias F = PipelineFixtures

    private let start: [PipelineAction] = [
        .setStatus(issue: 1, .inProgress),
        .startAgent(
            .code,
            issue: 1,
            task: .fixConflicts(pullRequest: 5, baseBranch: "main")
        )
    ]

    private func conflicting(
        _ number: Int = 5,
        issue: Int? = 1,
        state: PullRequestState = .open,
        mergeable: MergeableState = .conflicting,
        headBranch: String? = nil,
        isFromFork: Bool = false,
        feedback: [ProjectManager.Comment] = []
    ) -> PullRequest {
        F.pullRequest(
            number,
            issue: issue,
            isDraft: false,
            state: state,
            headBranch: headBranch,
            isFromFork: isFromFork,
            mergeable: mergeable,
            feedback: feedback
        )
    }

    private func snapshot(
        _ pullRequests: [PullRequest],
        issues: [ProjectManager.Issue] = [F.issue(1, status: .inReview)],
        comments: [ProjectManager.Comment] = [],
        runs: [AgentRun] = [],
        settings: RepositorySettings = .defaults(for: F.repository.id),
        cooldown: TimeInterval = 0
    ) -> PipelineSnapshot {
        F.snapshot(
            issues: issues,
            comments: [1: comments],
            pullRequests: pullRequests,
            runs: runs,
            settings: settings,
            cooldown: cooldown
        )
    }

    @Test func conflictingPullRequestStartsCode() {
        #expect(F.actions(snapshot([conflicting()])) == start)
    }

    @Test func conflictOnABaseBranchPassesItOn() {
        let pullRequest = F.pullRequest(
            5,
            isDraft: false,
            baseBranch: "develop",
            mergeable: .conflicting
        )
        #expect(
            F.actions(snapshot([pullRequest])).contains(
                .startAgent(
                    .code,
                    issue: 1,
                    task: .fixConflicts(pullRequest: 5, baseBranch: "develop")
                )
            )
        )
    }

    @Test(arguments: [
        MergeableState.mergeable,
        MergeableState.unknown
    ])
    func nothingStartsUnlessConflicting(state: MergeableState) {
        #expect(F.actions(snapshot([conflicting(mergeable: state)])).isEmpty)
    }

    @Test(arguments: [PullRequestState.merged, PullRequestState.closed])
    func nothingStartsForFinishedPullRequests(state: PullRequestState) {
        let actions = F.actions(snapshot([conflicting(state: state)]))
        #expect(!actions.contains {
            if case .startAgent = $0 { true } else { false }
        })
    }

    @Test func blockedBusyAndStrangerIssuesAreSkipped() {
        let blocked = F.issue(1, status: .inReview, labels: ["blocked"])
        #expect(
            F.actions(snapshot([conflicting()], issues: [blocked])).isEmpty
        )
        #expect(
            F.actions(
                snapshot([conflicting()], runs: [F.run(.code, .running)])
            ).isEmpty
        )
        let stranger = F.issue(1, status: .inReview, author: "stranger")
        #expect(
            F.actions(snapshot([conflicting()], issues: [stranger])).isEmpty
        )
    }

    @Test func otherBranchAndForkAreSkipped() {
        #expect(
            F.actions(
                snapshot([conflicting(headBranch: "feature/x")])
            ).isEmpty
        )
        #expect(
            F.actions(snapshot([conflicting(isFromFork: true)])).isEmpty
        )
    }

    @Test func pausedRepositoryStartsNothing() {
        var settings = RepositorySettings.defaults(for: F.repository.id)
        settings.isPaused = true
        #expect(
            F.actions(snapshot([conflicting()], settings: settings)).isEmpty
        )
    }

    @Test func cooldownHoldsBackTheFix() {
        var finished = F.run(.code, .succeeded, issue: 2, age: 10)
        finished.endedAt = F.now.addingTimeInterval(-5)
        let actions = F.actions(
            snapshot([conflicting()], runs: [finished], cooldown: 300)
        )
        #expect(actions.isEmpty)
    }

    @Test func pendingFeedbackWinsAndStartsOneRun() {
        let item = F.comment(10, path: "A.swift")
        let actions = F.actions(
            snapshot([conflicting(feedback: [item])])
        )
        let starts = actions.filter {
            if case .startAgent = $0 { true } else { false }
        }
        #expect(starts.count == 1)
        #expect(
            starts.first
                == .startAgent(
                    .code,
                    issue: 1,
                    task: .prFeedback(
                        pullRequest: 5,
                        baseBranch: "main",
                        commentIDs: [10]
                    )
                )
        )
    }

    @Test func twoConflictingPullRequestsStartOneRunPerPass() {
        let actions = F.actions(
            snapshot(
                [conflicting(5, issue: 1), conflicting(6, issue: 2)],
                issues: [
                    F.issue(1, status: .inReview),
                    F.issue(2, status: .inReview)
                ]
            )
        )
        let starts = actions.filter {
            if case .startAgent = $0 { true } else { false }
        }
        #expect(starts.count == 1)
    }

    @Test func attemptLimitCommentsAndBlocksInsteadOfStarting() {
        let runs = (0..<3).map { _ in F.run(.code, .failed, age: 100) }
        let actions = F.actions(snapshot([conflicting()], runs: runs))
        #expect(actions.count == 2)
        guard case .comment(let issue, let role, _) = actions[0] else {
            Testing.Issue.record("Expected a comment")
            return
        }
        #expect(issue == 1)
        #expect(role == .code)
        #expect(actions[1] == .addLabel(issue: 1, "blocked"))
    }
}
