import Foundation

nonisolated public enum MarkdownBlock: Sendable, Hashable {
    case heading(level: Int, text: AttributedString)
    case paragraph(AttributedString)
    /// marker is "•" or "3."; depth starts at 1.
    case listItem(marker: String, depth: Int, text: AttributedString)
    case code(String)
    case quote(AttributedString)
    case rule
}
