nonisolated public struct Question: Sendable, Hashable, Codable, Identifiable {
    /// Comment id, or pull request number for approvals.
    public let id: Int
    public let repositoryID: String
    public let issueNumber: Int
    public let role: AgentRole
    public let prompt: String
    public let options: [String]
    public let kind: QuestionKind

    public init(
        id: Int,
        repositoryID: String,
        issueNumber: Int,
        role: AgentRole,
        prompt: String,
        options: [String],
        kind: QuestionKind
    ) {
        self.id = id
        self.repositoryID = repositoryID
        self.issueNumber = issueNumber
        self.role = role
        self.prompt = prompt
        self.options = options
        self.kind = kind
    }
}
