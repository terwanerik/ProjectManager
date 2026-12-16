import Foundation

nonisolated public struct Comment: Sendable, Hashable, Codable, Identifiable {
    public let id: Int
    public let issueNumber: Int
    public let author: String
    public let body: String
    public let createdAt: Date

    public var marker: AgentMarker? { AgentMarker.parse(body) }

    /// Agents start every comment with the robot emoji; the marker can be
    /// missing when an agent forgets it.
    public var isFromAgent: Bool {
        marker != nil
            || body.trimmingCharacters(in: .whitespacesAndNewlines)
                .hasPrefix("🤖")
    }

    public init(
        id: Int,
        issueNumber: Int,
        author: String,
        body: String,
        createdAt: Date
    ) {
        self.id = id
        self.issueNumber = issueNumber
        self.author = author
        self.body = body
        self.createdAt = createdAt
    }
}
