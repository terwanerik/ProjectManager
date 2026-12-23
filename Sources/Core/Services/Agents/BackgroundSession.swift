import Foundation

/// One entry of `claude agents --json`.
nonisolated public struct BackgroundSession: Sendable, Hashable {
    /// The short id `claude stop` takes.
    public let id: String
    /// The full session UUID, which names the session's log file.
    public let sessionID: UUID
    public let state: BackgroundState
    /// The session runs no turn: `status` is `idle`.
    public let isIdle: Bool

    public init(
        id: String,
        sessionID: UUID,
        state: BackgroundState,
        isIdle: Bool = false
    ) {
        self.id = id
        self.sessionID = sessionID
        self.state = state
        self.isIdle = isIdle
    }
}
