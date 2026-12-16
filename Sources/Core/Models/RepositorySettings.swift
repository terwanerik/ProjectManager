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
    public var requireWorkflowApproval: Bool = true
    public var autoPublish: Bool = false
    public var runnerEnabled: Bool = true
    public var isPaused: Bool = false
    /// "<pr>@<headSHA>"
    public var approvedChanges: [String] = []
    /// The local git folder everything for this repository happens in.
    public var localPath: String?
    /// Shell commands the Build, Test and Publish workflows verify.
    public var buildCommand: String?
    public var testCommand: String?
    public var publishCommand: String?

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
        requireWorkflowApproval: Bool = true,
        autoPublish: Bool = false,
        runnerEnabled: Bool = true,
        isPaused: Bool = false,
        approvedChanges: [String] = [],
        localPath: String? = nil,
        buildCommand: String? = nil,
        testCommand: String? = nil,
        publishCommand: String? = nil
    ) {
        self.repositoryID = repositoryID
        self.pollInterval = pollInterval
        self.models = models
        self.attemptLimit = attemptLimit
        self.timeLimitMinutes = timeLimitMinutes
        self.allowedUsers = allowedUsers
        self.requireWorkflowApproval = requireWorkflowApproval
        self.autoPublish = autoPublish
        self.runnerEnabled = runnerEnabled
        self.isPaused = isPaused
        self.approvedChanges = approvedChanges
        self.localPath = localPath
        self.buildCommand = buildCommand
        self.testCommand = testCommand
        self.publishCommand = publishCommand
    }

    public static func defaults(
        for repositoryID: String
    ) -> RepositorySettings {
        RepositorySettings(repositoryID: repositoryID)
    }

    public func model(for role: AgentRole) -> ModelChoice {
        models[role] ?? role.defaultModel
    }
}
