import Foundation

nonisolated public enum PipelineAction: Sendable, Hashable, Codable {
    case startAgent(AgentRole, issue: Int, task: AgentTask)
    case setStatus(issue: Int, IssueStatus)
    case addLabel(issue: Int, String)
    case removeLabel(issue: Int, String)
    case dispatchWorkflow(AgentRole, pullRequest: Int)
    case setReadyForReview(pullRequest: Int)
    case convertToDraft(pullRequest: Int)
    case askUser(Question)
    case stopRun(UUID)
    case markProcessed(commentID: Int)
    case fileIssue(title: String, body: String, sourceRunID: Int)
}
