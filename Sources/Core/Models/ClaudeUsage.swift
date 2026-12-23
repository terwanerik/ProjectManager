import Foundation

/// Claude usage as last read: the session window and, when present, the
/// weekly one.
nonisolated public struct ClaudeUsage: Sendable, Hashable, Codable {
    public var session: UsageWindow
    public var week: UsageWindow?

    public init(session: UsageWindow, week: UsageWindow? = nil) {
        self.session = session
        self.week = week
    }

    public var highestPercent: Int {
        max(session.percent, week?.percent ?? 0)
    }

    /// The soonest known reset of either window.
    public var earliestReset: Date? {
        [session.resetsAt, week?.resetsAt].compactMap { $0 }.min()
    }
}
