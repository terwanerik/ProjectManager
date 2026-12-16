import Foundation

nonisolated public struct RateLimit: Sendable, Hashable, Codable {
    public let remaining: Int
    public let reset: Date

    public init(
        remaining: Int,
        reset: Date
    ) {
        self.remaining = remaining
        self.reset = reset
    }
}
