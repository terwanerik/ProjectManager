import Foundation

nonisolated public protocol WorktreeService: Sendable {
    /// Fetches origin. A new branch is cut from `origin/<base>`: the
    /// default branch, or the parent's branch of a stacked issue. An
    /// existing worktree is updated only without a merge commit
    /// (fast-forward to `origin/<branch>`, or moved to `origin/<base>`
    /// while it has no commits of its own), otherwise returned unchanged
    /// for the agent to merge.
    func prepare(
        _ repository: Repository,
        clone: URL,
        issue: Int,
        branch: String,
        base: String
    ) async throws(WorktreeError) -> URL
    func hasUnpushedWork(at url: URL) async throws(WorktreeError) -> Bool
    /// Throws `.unpushedWork` unless `discardingWork`.
    func remove(
        at url: URL,
        discardingWork: Bool
    ) async throws(WorktreeError)
    func worktrees() async throws(WorktreeError) -> [URL]
    /// Removes what a merged pull request left behind: the issue's
    /// worktree, local branch, settings file and DerivedData, then prunes
    /// remote refs. Throws `.unpushedWork` and touches nothing if the
    /// worktree has work beyond `mergedHead`.
    func cleanUp(
        _ repository: Repository,
        clone: URL,
        issue: Int,
        branch: String,
        mergedHead: String
    ) async throws(WorktreeError)
    /// Removes the leftovers of issues not in `keeping` (open issues and
    /// issues with a run): the `pm/issue-N` branch, the worktree, its
    /// settings file and DerivedData. Something is removed only when
    /// merging it into origin's default branch changes nothing, so work
    /// that is not on the base yet is kept and retried by a later sweep.
    func sweep(
        _ repository: Repository,
        clone: URL,
        keeping issues: Set<Int>
    ) async throws(WorktreeError) -> WorktreeSweep
}
