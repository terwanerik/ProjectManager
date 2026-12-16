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
}
