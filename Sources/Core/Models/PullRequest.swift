nonisolated public struct PullRequest: Sendable, Hashable, Codable,
    Identifiable
{
    public let number: Int
    public let nodeID: String
    public let repositoryID: String
    public var title: String
    public let headBranch: String
    public var headSHA: String
    public var isDraft: Bool
    public var state: PullRequestState
    public var checks: CheckState
    public var issueNumber: Int?
    public var baseBranch: String
    public var isFromFork: Bool
    public var mergeable: MergeableState
    /// Review and conversation items the Code agent should act on.
    public var feedback: [Comment]

    public var id: Int { number }

    public init(
        number: Int,
        nodeID: String,
        repositoryID: String,
        title: String,
        headBranch: String,
        headSHA: String,
        isDraft: Bool,
        state: PullRequestState,
        checks: CheckState,
        issueNumber: Int? = nil,
        baseBranch: String = "main",
        isFromFork: Bool = false,
        mergeable: MergeableState = .unknown,
        feedback: [Comment] = []
    ) {
        self.number = number
        self.nodeID = nodeID
        self.repositoryID = repositoryID
        self.title = title
        self.headBranch = headBranch
        self.headSHA = headSHA
        self.isDraft = isDraft
        self.state = state
        self.checks = checks
        self.issueNumber = issueNumber
        self.baseBranch = baseBranch
        self.isFromFork = isFromFork
        self.mergeable = mergeable
        self.feedback = feedback
    }
}
