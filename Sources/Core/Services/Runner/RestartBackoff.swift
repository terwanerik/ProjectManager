import Foundation

/// Decides whether a crashed runner restarts, and after how long: at most
/// `limit` restarts inside `window`, doubling the delay each time.
nonisolated public struct RestartBackoff: Sendable {
    public let limit: Int
    public let window: TimeInterval
    public let base: Duration
    private var crashes: [Date] = []

    public init(
        limit: Int = 3,
        window: TimeInterval = 600,
        base: Duration = .seconds(2)
    ) {
        self.limit = limit
        self.window = window
        self.base = base
    }

    /// The delay before the next start, or nil when the runner has crashed
    /// too often and should be marked failed.
    public mutating func recordCrash(at date: Date) -> Duration? {
        crashes.append(date)
        crashes.removeAll { date.timeIntervalSince($0) > window }
        guard crashes.count <= limit else { return nil }
        return base * (1 << (crashes.count - 1))
    }
}
