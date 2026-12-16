import Foundation

nonisolated public enum AgentEvent: Sendable, Hashable, Codable {
    case started(sessionID: UUID)
    case log(LogEntry)
    case finished(AgentOutcome)
}
