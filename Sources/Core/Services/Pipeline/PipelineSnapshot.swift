import Foundation

nonisolated public struct PipelineSnapshot: Sendable, Hashable, Codable {
    public let repository: Repository
    public let settings: RepositorySettings
    public let issues: [Issue]
    public let comments: [Int: [Comment]]
    public let pullRequests: [PullRequest]
    public let runs: [AgentRun]
    public let workflowRuns: [WorkflowRun]
    public let allowedUsers: Set<String>
    public let processedCommentIDs: Set<Int>
    public let now: Date
    /// Rest after a successful run before the next one starts.
    public let cooldown: TimeInterval

    public init(
        repository: Repository,
        settings: RepositorySettings,
        issues: [Issue],
        comments: [Int: [Comment]],
        pullRequests: [PullRequest],
        runs: [AgentRun],
        workflowRuns: [WorkflowRun],
        allowedUsers: Set<String>,
        processedCommentIDs: Set<Int>,
        now: Date,
        cooldown: TimeInterval = 0
    ) {
        self.repository = repository
        self.settings = settings
        self.issues = issues
        self.comments = comments
        self.pullRequests = pullRequests
        self.runs = runs
        self.workflowRuns = workflowRuns
        self.allowedUsers = allowedUsers
        self.processedCommentIDs = processedCommentIDs
        self.now = now
        self.cooldown = cooldown
    }
}
