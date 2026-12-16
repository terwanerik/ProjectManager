nonisolated public enum AllowedUsers: Sendable, Hashable, Codable {
    case collaborators
    case list([String])
}
