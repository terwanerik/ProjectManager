import Foundation

nonisolated public struct LogEntry: Sendable, Hashable, Codable, Identifiable {
    /// Line index in the session file.
    public let id: Int
    public let date: Date?
    public let kind: LogKind
    public let text: String

    public init(
        id: Int,
        date: Date?,
        kind: LogKind,
        text: String
    ) {
        self.id = id
        self.date = date
        self.kind = kind
        self.text = text
    }
}
