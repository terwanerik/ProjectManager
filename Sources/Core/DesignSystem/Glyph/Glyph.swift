import SwiftUI

/// A template-rendered design glyph, scaled with Dynamic Type.
public struct Glyph: View {
    public enum Size {
        /// 13 pt, next to body text.
        case inline
        /// 16 pt, in toolbars.
        case toolbar
    }

    private let name: GlyphName
    private let size: Size
    @ScaledMetric(relativeTo: .body) private var inlineSize: CGFloat = 13
    @ScaledMetric(relativeTo: .body) private var toolbarSize: CGFloat = 16

    public init(_ name: GlyphName, size: Size = .inline) {
        self.name = name
        self.size = size
    }

    public var body: some View {
        let side = size == .inline ? inlineSize : toolbarSize
        Image(name.assetName)
            .renderingMode(.template)
            .resizable()
            .scaledToFit()
            .frame(width: side, height: side)
            .accessibilityHidden(true)
    }
}

extension Image {
    public init(glyph: GlyphName) {
        self.init(glyph.assetName)
    }
}

private struct GlyphGrid: View {
    var body: some View {
        LazyVGrid(
            columns: [GridItem(.adaptive(minimum: 80))],
            spacing: Padding.m
        ) {
            ForEach(GlyphName.allCases, id: \.self) { name in
                VStack(spacing: Padding.xxs) {
                    HStack(spacing: Padding.xs) {
                        Glyph(name)
                        Glyph(name, size: .toolbar)
                    }
                    Text(name.rawValue)
                        .font(.pmCaption)
                        .foregroundStyle(Palette.ink2)
                }
            }
        }
        .padding(Padding.l)
        .frame(width: 480)
        .background(Palette.windowBackground)
    }
}

#Preview("Light") {
    GlyphGrid().preferredColorScheme(.light)
}

#Preview("Dark") {
    GlyphGrid().preferredColorScheme(.dark)
}

#Preview("Tinted") {
    GlyphGrid()
        .foregroundStyle(Color.accentColor)
        .preferredColorScheme(.light)
}
