import Testing
@testable import ProjectManager

struct IssueStackTests {
    private let stacks = [
        IssueStack(name: "auth", issues: [3, 5, 8]),
        IssueStack(name: "search", issues: [9])
    ]

    @Test func labelHasPrefix() {
        #expect(stacks[0].label == "stack:auth")
    }

    @Test func parentIsThePreviousMember() {
        #expect(IssueStack.parent(of: 5, in: stacks) == 3)
        #expect(IssueStack.parent(of: 8, in: stacks) == 5)
    }

    @Test func rootAndLooseIssuesHaveNoParent() {
        #expect(IssueStack.parent(of: 3, in: stacks) == nil)
        #expect(IssueStack.parent(of: 9, in: stacks) == nil)
        #expect(IssueStack.parent(of: 99, in: stacks) == nil)
    }

    @Test func childIsTheNextMember() {
        #expect(IssueStack.child(of: 3, in: stacks) == 5)
        #expect(IssueStack.child(of: 8, in: stacks) == nil)
    }

    @Test func branchNameRoundTrips() {
        #expect(IssueBranch.issue(from: IssueBranch.name(for: 12)) == 12)
        #expect(IssueBranch.issue(from: "feature/x") == nil)
    }
}
