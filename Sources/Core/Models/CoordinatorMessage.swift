import Foundation

nonisolated public struct CoordinatorMessage: Sendable, Hashable, Codable,
    Identifiable
{
    public let id: String
    public let author: MessageAuthor
    public let text: String
    public let date: Date?

    public init(
        id: String,
        author: MessageAuthor,
        text: String,
        date: Date?
    ) {
        self.id = id
        self.author = author
        self.text = text
        self.date = date
    }
}
