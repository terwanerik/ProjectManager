import Foundation

nonisolated public protocol LogStore: Sendable {
    func entries(sessionID: UUID, worktree: URL) async -> [LogEntry]
    /// Yields the full entry list again whenever the session grows.
    func follow(
        sessionID: UUID,
        worktree: URL
    ) async -> AsyncStream<[LogEntry]>
}
