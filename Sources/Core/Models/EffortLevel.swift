import Foundation

/// How hard a model works. The raw value is the argument passed to the
/// Claude CLI.
nonisolated public enum EffortLevel: String, Sendable, Hashable, Codable,
    CaseIterable
{
    case low
    case medium
    case high
    case xhigh
    case max

    /// Claude's own default, passed explicitly so the picker shows what
    /// runs.
    public static let standard: EffortLevel = .medium

    public var cliName: String { rawValue }

    public var displayName: String {
        switch self {
        case .low:
            String(localized: "Model.Effort.Low", defaultValue: "Low")
        case .medium:
            String(localized: "Model.Effort.Medium", defaultValue: "Medium")
        case .high:
            String(localized: "Model.Effort.High", defaultValue: "High")
        case .xhigh:
            String(
                localized: "Model.Effort.ExtraHigh",
                defaultValue: "Extra high"
            )
        case .max:
            String(localized: "Model.Effort.Max", defaultValue: "Max")
        }
    }
}
