import Testing
@testable import ProjectManager

struct StackBaseTests {
    private typealias F = PipelineFixtures

    private let stacks = [IssueStack(name: "auth", issues: [1, 2])]

    private func base(
        for issue: Int,
        _ pullRequests: [PullRequest]
    ) -> String {
        StackBase.branch(
            for: issue,
            stacks: stacks,
            pullRequests: pullRequests,
            defaultBranch: "main"
        )
    }

    @Test func rootUsesTheDefaultBranch() {
        #expect(base(for: 1, []) == "main")
    }

    @Test func childUsesTheParentBranchWhileItsPullRequestIsOpen() {
        #expect(base(for: 2, [F.pullRequest(10, issue: 1)]) == "pm/issue-1")
    }

    @Test func childUsesTheDefaultBranchOnceTheParentMerged() {
        let merged = F.pullRequest(10, issue: 1, state: .merged)
        #expect(base(for: 2, [merged]) == "main")
    }

    @Test func childWithoutAParentPullRequestUsesTheDefaultBranch() {
        #expect(base(for: 2, []) == "main")
    }
}
