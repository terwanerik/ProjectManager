import Foundation

/// One Claude usage window in the menu bar panel.
public struct UsageRow: Identifiable, Hashable, Sendable {
    public let id: String
    /// "Session" or "Week".
    public let title: String
    /// For example "23% used".
    public let value: String
    /// For example "Resets 3:40 PM"; empty when the reset is unknown.
    public let detail: String
    /// 0 to 1.
    public let fraction: Double

    public init(
        id: String,
        title: String,
        value: String,
        detail: String,
        fraction: Double
    ) {
        self.id = id
        self.title = title
        self.value = value
        self.detail = detail
        self.fraction = fraction
    }
}
