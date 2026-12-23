nonisolated extension AgentTask {
    /// A one-line description for logs; never includes the brief text.
    public var logDescription: String {
        switch self {
        case .triageNew:
            "triageNew"
        case .triageComment(let id):
            "triageComment(comment: \(id))"
        case .code(let brief, let id, let base):
            "code(brief: \(brief.map { "\($0.count) chars" } ?? "none"), "
                + "comment: \(id.map(String.init) ?? "none")"
                + (base.map { ", base: \($0)" } ?? "") + ")"
        case .answerComment(let id):
            "answerComment(comment: \(id))"
        case .prFeedback(let pr, let base, let ids):
            "prFeedback(pr: \(pr), base: \(base), comments: \(ids))"
        case .fixConflicts(let pr, let base):
            "fixConflicts(pr: \(pr), base: \(base))"
        }
    }
}
