import CoreGraphics

/// Spacing tokens (`space-1` to `space-6`).
nonisolated public enum Padding {
    /// `space-1`: glyph to label.
    public static let xxs: CGFloat = 4
    /// `space-2`: between cards and inside controls.
    public static let xs: CGFloat = 8
    /// `space-3`: card padding.
    public static let s: CGFloat = 12
    /// `space-4`: column and section padding.
    public static let m: CGFloat = 16
    /// `space-5`: content margins.
    public static let l: CGFloat = 20
    /// `space-6`: between home sections.
    public static let xl: CGFloat = 32
}
