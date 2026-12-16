nonisolated public enum WorkflowConclusion: String, Sendable, Hashable,
    Codable
{
    case success
    case failure
    case cancelled
    case skipped
}
