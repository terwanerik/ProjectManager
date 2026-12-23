import Foundation

/// One Claude usage window: how full it is and when it resets.
nonisolated public struct UsageWindow: Sendable, Hashable, Codable {
    public var percent: Int
    public var resetsAt: Date?

    public init(percent: Int, resetsAt: Date? = nil) {
        self.percent = percent
        self.resetsAt = resetsAt
    }
}
