nonisolated public enum ModelChoice: String, Sendable, Hashable, Codable,
    CaseIterable
{
    case opus
    case sonnet
    case haiku

    public var cliName: String {
        switch self {
        case .opus: "claude-opus-5-5"
        case .sonnet: "claude-sonnet-5-5"
        case .haiku: "claude-haiku-5-5"
        }
    }

    public var displayName: String {
        switch self {
        case .opus: "Opus 5.5"
        case .sonnet: "Sonnet 5.5"
        case .haiku: "Haiku 5.5"
        }
    }
}
