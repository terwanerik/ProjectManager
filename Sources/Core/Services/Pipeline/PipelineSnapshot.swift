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
        now: Date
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
    }
}
