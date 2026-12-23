nonisolated public enum AgentTask: Sendable, Hashable, Codable {
    case triageNew
    case triageComment(commentID: Int)
    /// `baseBranch` is the parent's branch of a stacked issue; nil means
    /// the default branch.
    case code(brief: String?, commentID: Int?, baseBranch: String? = nil)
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
        case .code(_, let id, _):
            id.map { [$0] } ?? []
        case .prFeedback(_, _, let ids):
            ids
        case .fixConflicts:
            []
        }
    }

    /// The branch this task works against, when the task itself says.
    public var baseBranch: String? {
        switch self {
        case .code(_, _, let base):
            base
        case .prFeedback(_, let base, _), .fixConflicts(_, let base):
            base
        case .triageNew, .triageComment, .answerComment:
            nil
        }
    }
}
