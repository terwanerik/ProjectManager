import Foundation

nonisolated public struct HistoryEvent: Sendable, Hashable, Codable,
    Identifiable
{
    public let id: String
    public let role: AgentRole?
    public let text: String
    public let date: Date

    public init(
        id: String,
        role: AgentRole?,
        text: String,
        date: Date
    ) {
        self.id = id
        self.role = role
        self.text = text
        self.date = date
    }
}
