import SwiftUI

/// How Shotty snapshots a preview. Shotty is linked into the test target
/// only; it finds this value in the preview's view tree by its type name
/// (`*.ShottyLayout`), so the app ships without any Shotty code.
public enum ShottyLayout: Sendable, Equatable {
    /// Natural size, no safe areas. The default.
    case component
    /// A whole screen: the device's size and safe areas.
    case screen
}

extension View {
    /// `#Preview { SettingsView(viewModel: …).shottyLayout(.screen) }`.
    /// Renders nothing; it only marks the preview for the snapshot test.
    public func shottyLayout(_ layout: ShottyLayout) -> some View {
        modifier(ShottyLayoutMarker(layout: layout))
    }
}

/// Carries the layout in the view's type so Shotty can read it.
public struct ShottyLayoutMarker: ViewModifier {
    public let layout: ShottyLayout

    public func body(content: Content) -> some View {
        content
    }
}
