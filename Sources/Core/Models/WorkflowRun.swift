import Foundation

nonisolated public struct WorkflowRun: Sendable, Hashable, Codable,
    Identifiable
{
    public let id: Int
    public let repositoryID: String
    public let workflowName: String
    public let workflowPath: String
    /// `.build` or `.test` when the workflow is ours.
    public let role: AgentRole?
    public let headBranch: String
    public let headSHA: String
    public var status: WorkflowRunStatus
    public var conclusion: WorkflowConclusion?
    public let url: URL
    public let createdAt: Date
    public let pullRequestNumber: Int?

    public init(
        id: Int,
        repositoryID: String,
        workflowName: String,
        workflowPath: String,
        role: AgentRole?,
        headBranch: String,
        headSHA: String,
        status: WorkflowRunStatus,
        conclusion: WorkflowConclusion? = nil,
        url: URL,
        createdAt: Date,
        pullRequestNumber: Int?
    ) {
        self.id = id
        self.repositoryID = repositoryID
        self.workflowName = workflowName
        self.workflowPath = workflowPath
        self.role = role
        self.headBranch = headBranch
        self.headSHA = headSHA
        self.status = status
        self.conclusion = conclusion
        self.url = url
        self.createdAt = createdAt
        self.pullRequestNumber = pullRequestNumber
    }
}
