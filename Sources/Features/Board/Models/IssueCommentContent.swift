import Foundation

/// One comment of the selected issue, ready to draw.
nonisolated public struct IssueCommentContent: Sendable, Hashable,
    Identifiable
{
    public let id: Int
    public let author: String
    /// Relative, e.g. "2 hours ago"; the ViewModel formats it.
    public let date: String
    public let body: [MarkdownBlock]
    /// Set when an agent posted it.
    public let agentRole: AgentRole?

    public init(
        id: Int,
        author: String,
        date: String,
        body: [MarkdownBlock],
        agentRole: AgentRole?
    ) {
        self.id = id
        self.author = author
        self.date = date
        self.body = body
        self.agentRole = agentRole
    }
}
