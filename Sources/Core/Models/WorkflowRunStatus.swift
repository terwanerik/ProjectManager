nonisolated public enum WorkflowRunStatus: String, Sendable, Hashable, Codable {
    case queued
    case inProgress
    case completed
}
