nonisolated public enum AgentTask: Sendable, Hashable, Codable {
    case triageNew
    case triageFailure(workflowRunID: Int)
    case triageComment(commentID: Int)
    case code(brief: String?)
    case answerComment(commentID: Int)
    case writeWorkflow
    case prFeedback(pullRequest: Int, commentIDs: [Int])
}
