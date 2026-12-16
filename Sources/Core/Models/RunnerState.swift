nonisolated public enum RunnerState: Sendable, Hashable, Codable {
    case notInstalled
    case offline
    case idle
    case busy(job: String)
    case failed(message: String)
}
