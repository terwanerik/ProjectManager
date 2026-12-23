import Foundation

/// Which branch an issue of a stack is cut from and opens its pull
/// request against.
nonisolated public enum StackBase {
    /// The parent's pull request that counts: open first, then merged,
    /// then closed.
    public static func parentPullRequest(
        of parent: Int,
        in pullRequests: [PullRequest]
    ) -> PullRequest? {
        let own = pullRequests.filter { $0.issueNumber == parent }
        return own.first { $0.state == .open }
            ?? own.first { $0.state == .merged }
            ?? own.first
    }

    /// The parent's branch while its pull request is open; the default
    /// branch for a root, or once the parent merged.
    public static func branch(
        for issue: Int,
        stacks: [IssueStack],
        pullRequests: [PullRequest],
        defaultBranch: String
    ) -> String {
        guard
            let parent = IssueStack.parent(of: issue, in: stacks),
            parentPullRequest(of: parent, in: pullRequests)?.state == .open
        else { return defaultBranch }
        return IssueBranch.name(for: parent)
    }
}
