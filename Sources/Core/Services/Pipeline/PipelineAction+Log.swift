import Foundation

nonisolated extension PipelineAction {
    /// A one-line description for logs; never includes prompt text.
    public var logDescription: String {
        switch self {
        case .startAgent(let role, let issue, let task):
            "startAgent(\(String(describing: role)), #\(issue), "
                + "\(task.logDescription))"
        case .setStatus(let issue, let status):
            "setStatus(#\(issue), \(String(describing: status)))"
        case .addLabel(let issue, let label):
            "addLabel(#\(issue), \(label))"
        case .removeLabel(let issue, let label):
            "removeLabel(#\(issue), \(label))"
        case .askUser(let question):
            "askUser(#\(question.issueNumber), id: \(question.id), "
                + "role: \(String(describing: question.role)), "
                + "kind: \(String(describing: question.kind)))"
        case .stopRun(let id):
            "stopRun(\(id.uuidString))"
        case .markProcessed(let id):
            "markProcessed(comment: \(id))"
        case .retarget(let pr, let base):
            "retarget(pr: \(pr), base: \(base))"
        case .cleanUp(let issue, let pr, let branch, let head):
            "cleanUp(#\(issue), pr: \(pr), branch: \(branch), "
                + "head: \(head.prefix(7)))"
        }
    }
}
