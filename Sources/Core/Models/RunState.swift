nonisolated public enum RunState: String, Sendable, Hashable, Codable {
    case queued
    case running
    case succeeded
    case failed
    case needsInput
    case stopped

    public var isActive: Bool { self == .queued || self == .running }
}
