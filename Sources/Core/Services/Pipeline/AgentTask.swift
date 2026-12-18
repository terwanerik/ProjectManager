nonisolated public enum AgentTask: Sendable, Hashable, Codable {
    case triageNew
    case triageComment(commentID: Int)
    case code(brief: String?, commentID: Int?)
    case answerComment(commentID: Int)
    case prFeedback(pullRequest: Int, baseBranch: String, commentIDs: [Int])
    case fixConflicts(pullRequest: Int, baseBranch: String)

    /// The comments this task handles: marked processed when its run
    /// starts, and given back when the run fails.
    public var commentIDs: [Int] {
        switch self {
        case .triageNew:
            []
        case .triageComment(let id), .answerComment(let id):
            [id]
        case .code(_, let id):
            id.map { [$0] } ?? []
        case .prFeedback(_, _, let ids):
            ids
        case .fixConflicts:
            []
        }
    }
}
