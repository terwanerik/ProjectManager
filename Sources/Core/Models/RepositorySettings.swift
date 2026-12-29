nonisolated public struct RepositorySettings: Sendable, Hashable, Codable,
    Identifiable
{
    public let repositoryID: String
    /// Seconds.
    public var pollInterval: Int = 300
    public var models: [AgentRole: ModelChoice] = defaultModels
    public var attemptLimit: Int = 3
    public var timeLimitMinutes: Int = 240
    public var allowedUsers: AllowedUsers = .collaborators
    public var isPaused: Bool = false
    /// The local git folder everything for this repository happens in.
    public var localPath: String?
    /// Shell commands the Build and Test subagents run.
    public var buildCommand: String?
    public var testCommand: String?
    /// Todo issue numbers in the order you queued them. Optional so older
    /// settings files still decode.
    public var queueOrder: [Int]?
    /// Groups of Todo issues built on each other. Optional so older
    /// settings files still decode.
    public var stacks: [IssueStack]?
    /// Effort per agent. Optional so older settings files still decode.
    public var efforts: [AgentRole: EffortLevel]?

    public var id: String { repositoryID }

    public static let defaultModels: [AgentRole: ModelChoice] = Dictionary(
        uniqueKeysWithValues: AgentRole.allCases.map { ($0, $0.defaultModel) }
    )

    public init(
        repositoryID: String,
        pollInterval: Int = 300,
        models: [AgentRole: ModelChoice] = defaultModels,
        attemptLimit: Int = 3,
        timeLimitMinutes: Int = 240,
        allowedUsers: AllowedUsers = .collaborators,
        isPaused: Bool = false,
        localPath: String? = nil,
        buildCommand: String? = nil,
        testCommand: String? = nil,
        queueOrder: [Int]? = nil,
        stacks: [IssueStack]? = nil,
        efforts: [AgentRole: EffortLevel]? = nil
    ) {
        self.repositoryID = repositoryID
        self.pollInterval = pollInterval
        self.models = models
        self.attemptLimit = attemptLimit
        self.timeLimitMinutes = timeLimitMinutes
        self.allowedUsers = allowedUsers
        self.isPaused = isPaused
        self.localPath = localPath
        self.buildCommand = buildCommand
        self.testCommand = testCommand
        self.queueOrder = queueOrder
        self.stacks = stacks
        self.efforts = efforts
    }

    public static func defaults(
        for repositoryID: String
    ) -> RepositorySettings {
        RepositorySettings(repositoryID: repositoryID)
    }

    public func effort(for role: AgentRole) -> EffortLevel {
        efforts?[role] ?? .standard
    }

    public func model(for role: AgentRole) -> ModelChoice {
        models[role] ?? role.defaultModel
    }
}
