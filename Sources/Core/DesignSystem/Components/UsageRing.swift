import AppKit
import OSLog
import SwiftUI

/// A ring that fills clockwise from 12 o'clock with how much of the
/// Claude usage is spent, with a tick where the limit sits. No fraction
/// shows the track and a dash for unknown. Over the limit the arc turns
/// attention colored and a dot fills the centre.
public struct UsageRing: View {
    private let fraction: Double?
    private let limit: Double
    private let size: CGFloat
    private let lineWidth: CGFloat
    private let isOver: Bool

    public init(
        fraction: Double?,
        limit: Double,
        size: CGFloat = 18,
        lineWidth: CGFloat = 2.5,
        isOver: Bool = false
    ) {
        self.fraction = fraction
        self.limit = limit
        self.size = size
        self.lineWidth = lineWidth
        self.isOver = isOver
    }

    public var body: some View {
        ZStack {
            Circle()
                .inset(by: lineWidth / 2)
                .stroke(.primary.opacity(0.25), lineWidth: lineWidth)
            if let fraction {
                Circle()
                    .inset(by: lineWidth / 2)
                    .trim(from: 0, to: min(max(fraction, 0), 1))
                    .stroke(
                        arcStyle,
                        style: StrokeStyle(lineWidth: lineWidth)
                    )
                    .rotationEffect(.degrees(-90))
                LimitTick(limit: limit, lineWidth: lineWidth)
                    .stroke(.primary, lineWidth: 1.5)
                if isOver {
                    Circle()
                        .fill(Palette.attention)
                        .frame(width: size * 0.25, height: size * 0.25)
                }
            } else {
                Capsule()
                    .fill(.primary.opacity(0.6))
                    .frame(width: size * 0.3, height: lineWidth * 0.6)
            }
        }
        .frame(width: size, height: size)
    }

    private var arcStyle: AnyShapeStyle {
        isOver ? AnyShapeStyle(Palette.attention) : AnyShapeStyle(.primary)
    }
}

/// A short radial line across the ring at the limit.
nonisolated private struct LimitTick: Shape {
    let limit: Double
    let lineWidth: CGFloat

    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let radius = min(rect.width, rect.height) / 2 - lineWidth / 2
        let angle = Angle.degrees(min(max(limit, 0), 1) * 360 - 90).radians
        let inner = radius - lineWidth / 2 - 1.5
        let outer = radius + lineWidth / 2
        var path = Path()
        path.move(
            to: CGPoint(
                x: center.x + cos(angle) * inner,
                y: center.y + sin(angle) * inner
            )
        )
        path.addLine(
            to: CGPoint(
                x: center.x + cos(angle) * outer,
                y: center.y + sin(angle) * outer
            )
        )
        return path
    }
}

/// The ring as a template image, for the menu bar label.
public enum UsageRingImage {
    private static let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "App",
        category: "UsageRingImage"
    )

    @MainActor
    public static func image(
        fraction: Double?,
        limit: Double,
        isOver: Bool
    ) -> NSImage {
        let renderer = ImageRenderer(
            content: UsageRing(
                fraction: fraction,
                limit: limit,
                isOver: isOver
            )
            .foregroundStyle(.black)
        )
        renderer.scale = max(2, NSScreen.main?.backingScaleFactor ?? 2)
        guard let image = renderer.nsImage else {
            logger.error("Rendering the usage ring failed")
            return NSImage(size: NSSize(width: 18, height: 18))
        }
        image.isTemplate = true
        return image
    }
}

private func rings() -> some View {
    HStack(spacing: Padding.m) {
        UsageRing(fraction: 0, limit: 0.8)
        UsageRing(fraction: 0.5, limit: 0.8)
        UsageRing(fraction: 0.85, limit: 0.8, isOver: true)
        UsageRing(fraction: nil, limit: 0.8)
    }
    .padding(Padding.m)
}

#Preview("Rings") {
    rings()
}

#Preview("Rings, dark") {
    rings()
        .background(Palette.windowBackground)
        .preferredColorScheme(.dark)
}

#Preview("Large") {
    HStack(spacing: Padding.m) {
        UsageRing(fraction: 0.5, limit: 0.8, size: 64, lineWidth: 8)
        UsageRing(
            fraction: 0.9,
            limit: 0.8,
            size: 64,
            lineWidth: 8,
            isOver: true
        )
        UsageRing(fraction: nil, limit: 0.8, size: 64, lineWidth: 8)
    }
    .padding(Padding.m)
}
