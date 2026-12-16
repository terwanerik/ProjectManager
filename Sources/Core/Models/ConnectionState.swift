import Foundation

nonisolated public enum ConnectionState: Sendable, Hashable, Codable {
    case online
    case offline
    case rateLimited(until: Date)
}
