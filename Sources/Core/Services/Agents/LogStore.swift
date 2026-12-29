import Foundation

nonisolated public protocol LogStore: Sendable {
    func entries(sessionID: UUID, worktree: URL) async -> [LogEntry]
    /// The last assistant text of the session, untruncated.
    func lastAssistantText(sessionID: UUID, worktree: URL) async -> String?
    /// Yields the full entry list again whenever the session grows.
    func follow(
        sessionID: UUID,
        worktree: URL
    ) async -> AsyncStream<[LogEntry]>
}
