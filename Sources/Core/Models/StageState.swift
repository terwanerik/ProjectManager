nonisolated public enum StageState: String, Sendable, Hashable, Codable {
    case pending
    case running
    case done
    case failed
    case blocked
}
