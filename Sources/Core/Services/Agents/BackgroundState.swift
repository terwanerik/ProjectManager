/// Where a `claude --bg` session is, as `claude agents` reports it.
nonisolated public enum BackgroundState: Sendable, Hashable {
    case running
    case done
    case stopped
    /// Blocked on user input.
    case waiting
}
