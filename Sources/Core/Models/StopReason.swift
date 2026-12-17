/// Why a run was stopped before it could finish on its own.
nonisolated public enum StopReason: String, Sendable, Hashable, Codable {
    case user
    case timeLimit
}
