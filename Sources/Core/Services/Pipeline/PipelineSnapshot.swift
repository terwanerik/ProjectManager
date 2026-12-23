import Foundation

nonisolated public struct PipelineSnapshot: Sendable, Hashable, Codable {
    public let repository: Repository
    public let settings: RepositorySettings
    public let issues: [Issue]
    public let comments: [Int: [Comment]]
    public let pullRequests: [PullRequest]
    public let runs: [AgentRun]
    public let allowedUsers: Set<String>
    public let processedCommentIDs: Set<Int>
    /// Merged pull requests whose leftovers were already dealt with.
    public let cleanedPullRequests: Set<Int>
    public let now: Date
    /// Rest after a successful run before the next one starts.
    public let cooldown: TimeInterval
    /// True while Claude usage is over the limit: no agent starts.
    public let usageBlocked: Bool

    public init(
        repository: Repository,
        settings: RepositorySettings,
        issues: [Issue],
        comments: [Int: [Comment]],
        pullRequests: [PullRequest],
        runs: [AgentRun],
        allowedUsers: Set<String>,
        processedCommentIDs: Set<Int>,
        cleanedPullRequests: Set<Int> = [],
        now: Date,
        cooldown: TimeInterval = 0,
        usageBlocked: Bool = false
    ) {
        self.repository = repository
        self.settings = settings
        self.issues = issues
        self.comments = comments
        self.pullRequests = pullRequests
        self.runs = runs
        self.allowedUsers = allowedUsers
        self.processedCommentIDs = processedCommentIDs
        self.cleanedPullRequests = cleanedPullRequests
        self.now = now
        self.cooldown = cooldown
        self.usageBlocked = usageBlocked
    }
}
