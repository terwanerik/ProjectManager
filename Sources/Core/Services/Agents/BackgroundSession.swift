/// One entry of `claude agents --json`.
nonisolated public struct BackgroundSession: Sendable, Hashable {
    /// The short id `claude stop` takes.
    public let id: String
    public let state: BackgroundState

    public init(id: String, state: BackgroundState) {
        self.id = id
        self.state = state
    }
}
