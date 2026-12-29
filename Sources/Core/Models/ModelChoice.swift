import Foundation

/// The raw value is the argument passed to the Claude CLI. The latest cases
/// are aliases that move forward on their own; the pinned cases name a
/// specific version.
nonisolated public enum ModelChoice: String, Sendable, Hashable, Codable,
    CaseIterable
{
    case opus = "opus"
    case sonnet = "sonnet"
    case haiku = "haiku"
    case opus5_6 = "claude-opus-5-6"
    case opus5_5 = "claude-opus-5-5"
    case sonnet5_6 = "claude-sonnet-5-6"
    case sonnet5_5 = "claude-sonnet-5-5"
    case haiku5_5 = "claude-haiku-5-5"

    public static let latest: [ModelChoice] = [.opus, .sonnet, .haiku]
    public static let pinned: [ModelChoice] = [
        .opus5_6, .opus5_5, .sonnet5_6, .sonnet5_5, .haiku5_5
    ]

    public var cliName: String { rawValue }

    public var family: ModelFamily {
        switch self {
        case .opus, .opus5_6, .opus5_5: .opus
        case .sonnet, .sonnet5_6, .sonnet5_5: .sonnet
        case .haiku, .haiku5_5: .haiku
        }
    }

    public var isLatest: Bool {
        switch self {
        case .opus, .sonnet, .haiku: true
        case .opus5_6, .opus5_5, .sonnet5_6, .sonnet5_5, .haiku5_5: false
        }
    }

    public var displayName: String {
        switch self {
        case .opus:
            String(
                localized: "Model.Choice.Opus",
                defaultValue: "Opus (latest)"
            )
        case .sonnet:
            String(
                localized: "Model.Choice.Sonnet",
                defaultValue: "Sonnet (latest)"
            )
        case .haiku:
            String(
                localized: "Model.Choice.Haiku",
                defaultValue: "Haiku (latest)"
            )
        case .opus5_6:
            String(
                localized: "Model.Choice.Opus5_6",
                defaultValue: "Opus 5.6"
            )
        case .opus5_5:
            String(
                localized: "Model.Choice.Opus5_5",
                defaultValue: "Opus 5.5"
            )
        case .sonnet5_6:
            String(
                localized: "Model.Choice.Sonnet5_6",
                defaultValue: "Sonnet 5.6"
            )
        case .sonnet5_5:
            String(
                localized: "Model.Choice.Sonnet5_5",
                defaultValue: "Sonnet 5.5"
            )
        case .haiku5_5:
            String(
                localized: "Model.Choice.Haiku5_5",
                defaultValue: "Haiku 5.5"
            )
        }
    }
}
