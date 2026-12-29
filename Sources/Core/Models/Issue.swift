import Foundation

nonisolated public struct Issue: Sendable, Hashable, Codable, Identifiable {
    public let number: Int
    public let nodeID: String
    public let repositoryID: String
    public var title: String
    public var body: String
    public let author: String
    public var status: IssueStatus
    public var labels: [String]
    public var assignees: [String]
    public var pullRequestNumber: Int?
    public var updatedAt: Date

    public var id: Int { number }

    public var type: IssueType? {
        labels.lazy.compactMap { IssueType(rawValue: $0) }.first
    }

    public var isReady: Bool { labels.contains(IssueLabel.ready) }

    public var isBlocked: Bool { labels.contains(IssueLabel.blocked) }

    public var marker: AgentMarker? { AgentMarker.parse(body) }

    /// The agent that filed this issue: from the hidden marker, else from a
    /// trailing `Filed by <Role> from #<n>` line (issues filed earlier).
    public var filingAgent: AgentRole? {
        if let marker { return marker.role }
        guard
            let last = body.split(
                whereSeparator: \.isNewline
            ).last(where: {
                !$0.trimmingCharacters(in: .whitespaces).isEmpty
            })
        else { return nil }
        let line = last.trimmingCharacters(in: .whitespaces)
        return AgentRole.allCases.first { role in
            let prefix = "Filed by \(role.name) from #"
            guard line.hasPrefix(prefix) else { return false }
            let digits = line.dropFirst(prefix.count)
            return !digits.isEmpty && digits.allSatisfy(\.isNumber)
        }
    }

    public init(
        number: Int,
        nodeID: String,
        repositoryID: String,
        title: String,
        body: String,
        author: String,
        status: IssueStatus,
        labels: [String],
        assignees: [String],
        pullRequestNumber: Int? = nil,
        updatedAt: Date
    ) {
        self.number = number
        self.nodeID = nodeID
        self.repositoryID = repositoryID
        self.title = title
        self.body = body
        self.author = author
        self.status = status
        self.labels = labels
        self.assignees = assignees
        self.pullRequestNumber = pullRequestNumber
        self.updatedAt = updatedAt
    }
}
