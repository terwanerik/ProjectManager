import Foundation
import OSLog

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
    /// What the run was started for; `nil` for older runs.
    public var task: AgentTask?
    /// `nil` for older runs, which get no `--effort` flag.
    public var effort: EffortLevel?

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
        resumedAt: Date? = nil,
        task: AgentTask? = nil,
        effort: EffortLevel? = nil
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
        self.task = task
        self.effort = effort
    }

    /// A missing or unreadable `task` becomes `nil`, so that a change to
    /// `AgentTask` does not make the run history unreadable.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        repositoryID = try c.decode(String.self, forKey: .repositoryID)
        issueNumber = try c.decodeIfPresent(Int.self, forKey: .issueNumber)
        role = try c.decode(AgentRole.self, forKey: .role)
        model = try c.decode(ModelChoice.self, forKey: .model)
        state = try c.decode(RunState.self, forKey: .state)
        sessionID = try c.decode(UUID.self, forKey: .sessionID)
        attempt = try c.decode(Int.self, forKey: .attempt)
        startedAt = try c.decode(Date.self, forKey: .startedAt)
        endedAt = try c.decodeIfPresent(Date.self, forKey: .endedAt)
        worktreePath = try c.decodeIfPresent(
            String.self,
            forKey: .worktreePath
        )
        branch = try c.decodeIfPresent(String.self, forKey: .branch)
        summary = try c.decode(String.self, forKey: .summary)
        stopReason = try c.decodeIfPresent(
            StopReason.self,
            forKey: .stopReason
        )
        resumedAt = try c.decodeIfPresent(Date.self, forKey: .resumedAt)
        effort = try c.decodeIfPresent(EffortLevel.self, forKey: .effort)
        do {
            task = try c.decodeIfPresent(AgentTask.self, forKey: .task)
        } catch {
            Logger(
                subsystem: Bundle.main.bundleIdentifier ?? "App",
                category: "AgentRun"
            ).error("Run task unreadable: \(error.localizedDescription)")
            task = nil
        }
    }
}
