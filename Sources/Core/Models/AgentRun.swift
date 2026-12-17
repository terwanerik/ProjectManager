import Foundation

nonisolated public struct AgentRun: Sendable, Hashable, Codable, Identifiable {
    public let id: UUID
    public let repositoryID: String
    public let issueNumber: Int?
    public let role: AgentRole
    public var model: ModelChoice
    public var state: RunState
    public var sessionID: UUID
    public var attempt: Int
    public let startedAt: Date
    public var endedAt: Date?
    public var worktreePath: String?
    public var branch: String?
    public var summary: String
    public var stopReason: StopReason?
    /// Set when a run is picked up again; restarts the time limit.
    public var resumedAt: Date?

    public init(
        id: UUID,
        repositoryID: String,
        issueNumber: Int?,
        role: AgentRole,
        model: ModelChoice,
        state: RunState,
        sessionID: UUID,
        attempt: Int,
        startedAt: Date,
        endedAt: Date? = nil,
        worktreePath: String? = nil,
        branch: String? = nil,
        summary: String,
        stopReason: StopReason? = nil,
        resumedAt: Date? = nil
    ) {
        self.id = id
        self.repositoryID = repositoryID
        self.issueNumber = issueNumber
        self.role = role
        self.model = model
        self.state = state
        self.sessionID = sessionID
        self.attempt = attempt
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.worktreePath = worktreePath
        self.branch = branch
        self.summary = summary
        self.stopReason = stopReason
        self.resumedAt = resumedAt
    }
}
