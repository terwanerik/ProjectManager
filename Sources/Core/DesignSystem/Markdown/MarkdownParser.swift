import Foundation
import OSLog

/// Splits markdown into blocks with Foundation's parser.
nonisolated public enum MarkdownParser {
    private static let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "App",
        category: "MarkdownParser"
    )

    public static func blocks(from markdown: String) -> [MarkdownBlock] {
        let trimmed = stripComments(markdown)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        let attributed: AttributedString
        do {
            attributed = try AttributedString(
                markdown: trimmed,
                options: .init(
                    allowsExtendedAttributes: false,
                    interpretedSyntax: .full,
                    failurePolicy: .returnPartiallyParsedIfPossible
                )
            )
        } catch {
            logger.debug("Markdown failed: \(error.localizedDescription)")
            return [.paragraph(AttributedString(trimmed))]
        }
        var blocks: [MarkdownBlock] = []
        var row: (id: Int, cells: [AttributedString])?
        func flushRow() {
            guard let pending = row else { return }
            var joined = AttributedString()
            for (index, cell) in pending.cells.enumerated() {
                if index > 0 { joined.append(AttributedString("  |  ")) }
                joined.append(cell)
            }
            blocks.append(.paragraph(joined))
            row = nil
        }
        for (intent, range) in attributed.runs[\.presentationIntent] {
            var text = AttributedString(attributed[range])
            text.presentationIntent = nil
            let components = intent?.components ?? []
            if let rowID = components.first(where: {
                switch $0.kind {
                case .tableRow, .tableHeaderRow: true
                default: false
                }
            })?.identity {
                if row?.id != rowID {
                    flushRow()
                    row = (rowID, [])
                }
                row?.cells.append(text)
                continue
            }
            flushRow()
            blocks.append(block(for: components, text: text))
        }
        flushRow()
        return blocks
    }

    // MARK: Private

    private static func stripComments(_ markdown: String) -> String {
        var result = markdown
        while
            let start = result.range(of: "<!--"),
            let end = result.range(
                of: "-->",
                range: start.upperBound..<result.endIndex
            )
        {
            result.removeSubrange(start.lowerBound..<end.upperBound)
        }
        return result
    }

    /// Components list the innermost first.
    private static func block(
        for components: [PresentationIntent.IntentType],
        text: AttributedString
    ) -> MarkdownBlock {
        var level: Int?
        var ordinal: Int?
        var nearestListIsOrdered: Bool?
        var depth = 0
        var isCode = false
        var isRule = false
        var isQuote = false
        for component in components {
            switch component.kind {
            case .codeBlock: isCode = true
            case .header(let value): level = value
            case .thematicBreak: isRule = true
            case .listItem(let value): ordinal = value
            case .blockQuote: isQuote = true
            case .orderedList:
                depth += 1
                if nearestListIsOrdered == nil { nearestListIsOrdered = true }
            case .unorderedList:
                depth += 1
                if nearestListIsOrdered == nil { nearestListIsOrdered = false }
            default: break
            }
        }
        if isCode {
            var code = String(text.characters)
            if code.hasSuffix("\n") { code.removeLast() }
            return .code(code)
        }
        if let level { return .heading(level: level, text: text) }
        if isRule { return .rule }
        if let ordinal {
            let marker = nearestListIsOrdered == true ? "\(ordinal)." : "•"
            return .listItem(marker: marker, depth: max(depth, 1), text: text)
        }
        if isQuote { return .quote(text) }
        return .paragraph(text)
    }
}
