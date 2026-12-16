import SwiftUI

/// A small outlined capsule: an issue type, or the `ready` label.
public struct LabelChip: View {
    private let text: String
    private let glyph: GlyphName?
    private let tint: Color

    public init(
        _ text: String,
        glyph: GlyphName? = nil,
        tint: Color = Palette.ink2
    ) {
        self.text = text
        self.glyph = glyph
        self.tint = tint
    }

    public var body: some View {
        HStack(spacing: Padding.xxs) {
            if let glyph {
                Glyph(glyph)
            }
            Text(text)
        }
        .font(.pmCaption)
        .foregroundStyle(tint)
        .lineLimit(1)
        .padding(.horizontal, Padding.xs)
        .padding(.vertical, Padding.xxs)
        .overlay(Capsule().stroke(tint.opacity(0.5), lineWidth: 1))
        .fixedSize()
    }
}

#Preview("Chips") {
    HStack(spacing: Padding.xs) {
        LabelChip("bug")
        LabelChip("enhancement")
        LabelChip("ready", glyph: .check, tint: Palette.ok)
    }
    .padding(Padding.m)
}

#Preview("Chips, dark") {
    HStack(spacing: Padding.xs) {
        LabelChip("bug")
        LabelChip("ready", glyph: .check, tint: Palette.ok)
    }
    .padding(Padding.m)
    .background(Palette.windowBackground)
    .preferredColorScheme(.dark)
}
