nonisolated public enum LogKind: String, Sendable, Hashable, Codable {
    case user
    case assistant
    case tool
    case toolResult
    case system
    case error
}
