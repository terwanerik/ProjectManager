nonisolated public enum CheckState: String, Sendable, Hashable, Codable {
    case none
    case pending
    case passing
    case failing
}
