nonisolated public enum IssueCloseReason: String, Sendable, Hashable,
    Codable
{
    case completed
    case notPlanned

    /// The `state_reason` GitHub expects.
    public var gitHubValue: String {
        switch self {
        case .completed: "completed"
        case .notPlanned: "not_planned"
        }
    }
}
