nonisolated public enum AgentTask: Sendable, Hashable, Codable {
    case triageNew
    case triageComment(commentID: Int)
    case code(brief: String?, commentID: Int?)
    case answerComment(commentID: Int)
    case prFeedback(pullRequest: Int, commentIDs: [Int])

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
        case .prFeedback(_, let ids):
            ids
        }
    }
}
