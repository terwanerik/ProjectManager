import SwiftUI

extension Font {
    /// Token `large-title`.
    public static let pmLargeTitle = Font.largeTitle.bold()
    /// Token `title`.
    public static let pmTitle = Font.title2.bold()
    /// Token `headline`.
    public static let pmHeadline = Font.headline
    /// Token `body`.
    public static let pmBody = Font.body
    /// Token `callout`.
    public static let pmCallout = Font.callout
    /// Token `caption`.
    public static let pmCaption = Font.caption.weight(.medium)
    /// Token `log`: logs, branches, paths.
    public static let pmLog = Font.system(.callout, design: .monospaced)
    /// Token `ref`: issue and PR numbers, run IDs.
    public static let pmRef =
        Font.system(.caption, design: .monospaced).weight(.medium)
}
