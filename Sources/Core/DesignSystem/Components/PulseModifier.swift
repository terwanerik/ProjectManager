import SwiftUI

extension View {
    /// Repeating 0.45 to 1 opacity pulse; still when Reduce Motion is on.
    public func pmPulse(_ active: Bool) -> some View {
        modifier(PulseModifier(active: active))
    }
}

private struct PulseModifier: ViewModifier {
    let active: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        if active && !reduceMotion {
            content.phaseAnimator([1.0, 0.45]) { view, opacity in
                view.opacity(opacity)
            } animation: { _ in
                .easeInOut(duration: 0.9)
            }
        } else {
            content
        }
    }
}
