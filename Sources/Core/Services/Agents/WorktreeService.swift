import Foundation

nonisolated public protocol WorktreeService: Sendable {
    func prepare(
        _ repository: Repository,
        clone: URL,
        issue: Int,
        branch: String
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
}
