import Foundation

/// Plain data for one `AgentRow`; the ViewModel owns every string in it.
public struct AgentRowModel: Identifiable, Hashable {
    public let id: UUID
    public let role: AgentRole
    public let state: RunState
    /// "Code · #142".
    public let title: String
    public let summary: String
    /// "Opus (latest) · worktree 142".
    public let detail: String
    /// Spoken state, for accessibility.
    public let stateLabel: String
    public let startedAt: Date
    public let endedAt: Date?
    /// Previews and snapshots freeze the clock here.
    public let frozenNow: Date?

    public init(
        id: UUID,
        role: AgentRole,
        state: RunState,
        title: String,
        summary: String,
        detail: String,
        stateLabel: String,
        startedAt: Date,
        endedAt: Date?,
        frozenNow: Date?
    ) {
        self.id = id
        self.role = role
        self.state = state
        self.title = title
        self.summary = summary
        self.detail = detail
        self.stateLabel = stateLabel
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.frozenNow = frozenNow
    }

    /// Nil while the run is live and the clock should tick.
    public var referenceDate: Date? { endedAt ?? frozenNow }

    public func elapsedText(at date: Date) -> String {
        Self.duration(from: startedAt, to: date)
    }

    /// "m:ss".
    public static func duration(from start: Date, to end: Date) -> String {
        let seconds = max(0, Int(end.timeIntervalSince(start)))
        return String(format: "%d:%02d", seconds / 60, seconds % 60)
    }
}
