import Foundation

/// One column of the board, ready to draw.
nonisolated public struct BoardColumnContent: Sendable, Hashable, Identifiable
{
    public let status: IssueStatus
    public let title: String
    public let subtitle: String?
    public let count: Int
    public let cards: [IssueCardContent]
    /// Backlog and Todo have a `+`.
    public let showsAdd: Bool

    public var id: IssueStatus { status }

    public init(
        status: IssueStatus,
        title: String,
        subtitle: String?,
        count: Int,
        cards: [IssueCardContent],
        showsAdd: Bool
    ) {
        self.status = status
        self.title = title
        self.subtitle = subtitle
        self.count = count
        self.cards = cards
        self.showsAdd = showsAdd
    }
}
