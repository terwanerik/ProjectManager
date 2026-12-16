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
