import Foundation

nonisolated public enum PipelineAction: Sendable, Hashable, Codable {
    case startAgent(AgentRole, issue: Int, task: AgentTask)
    case setStatus(issue: Int, IssueStatus)
    case addLabel(issue: Int, String)
    case removeLabel(issue: Int, String)
    case askUser(Question)
    case stopRun(UUID)
    case markProcessed(commentID: Int)
    case cleanUp(
        issue: Int,
        pullRequest: Int,
        branch: String,
        mergedHead: String
    )
}
