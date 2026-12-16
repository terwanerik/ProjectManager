import SwiftUI

/// Draws parsed markdown blocks.
public struct MarkdownView: View {
    private let blocks: [MarkdownBlock]

    public init(blocks: [MarkdownBlock]) {
        self.blocks = blocks
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: Padding.xs) {
            ForEach(blocks.indices, id: \.self) { index in
                BlockView(block: blocks[index])
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .textSelection(.enabled)
    }
}

private struct BlockView: View {
    let block: MarkdownBlock

    var body: some View {
        switch block {
        case .heading(let level, let text):
            Text(text).font(Self.font(forLevel: level))
        case .paragraph(let text):
            Text(text).font(.pmBody)
        case .listItem(let marker, let depth, let text):
            HStack(alignment: .firstTextBaseline, spacing: Padding.xs) {
                Text(marker)
                    .font(.pmBody)
                    .foregroundStyle(Palette.ink2)
                Text(text).font(.pmBody)
            }
            .padding(.leading, CGFloat(depth - 1) * Padding.m)
        case .code(let code):
            Text(code)
                .font(.pmLog)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(Padding.xs)
                .background(
                    Palette.controlBackground,
                    in: RoundedRectangle(cornerRadius: Radius.control)
                )
        case .quote(let text):
            HStack(spacing: Padding.xs) {
                Rectangle()
                    .fill(Palette.separator)
                    .frame(width: Padding.xxs)
                Text(text)
                    .font(.pmBody)
                    .foregroundStyle(Palette.ink2)
            }
        case .rule:
            Divider()
        }
    }

    private static func font(forLevel level: Int) -> Font {
        switch level {
        case 1: .pmTitle
        case 2: .pmHeadline
        default: Font.pmBody.bold()
        }
    }
}

private let sample = """
    # Heading

    A paragraph with **bold**, `code` and a [link](https://example.com).

    - First
      - Nested
    - Second

    1. One
    2. Two

    ```
    let x = 1 * 2
    ```

    > A quote

    ---
    """

#Preview("Typical") {
    MarkdownView(blocks: MarkdownParser.blocks(from: sample))
        .padding(Padding.m)
        .frame(width: 360)
}

#Preview("Empty") {
    MarkdownView(blocks: [])
        .padding(Padding.m)
        .frame(width: 360, height: 60)
}

#Preview("Long strings") {
    MarkdownView(
        blocks: MarkdownParser.blocks(
            from: String(
                repeating: "A very long line of markdown text. ",
                count: 12
            )
        )
    )
    .padding(Padding.m)
    .frame(width: 360)
}

#Preview("Typical, dark") {
    MarkdownView(blocks: MarkdownParser.blocks(from: sample))
        .padding(Padding.m)
        .frame(width: 360)
        .preferredColorScheme(.dark)
}
