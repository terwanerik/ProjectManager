import CoreGraphics

/// Corner radius tokens. Use `Capsule()` for the capsule radius.
nonisolated public enum Radius {
    /// `radius-segment`: stage track segments.
    public static let segment: CGFloat = 2
    /// `radius-control`: sidebar rows, fields, log rows.
    public static let control: CGFloat = 8
    /// `radius-card`: issue cards, grouped boxes.
    public static let card: CGFloat = 12
    /// `radius-panel`: sidebar, inspector, column wells.
    public static let panel: CGFloat = 18
    /// `radius-window`: window corner (the system draws it).
    public static let window: CGFloat = 26
}
