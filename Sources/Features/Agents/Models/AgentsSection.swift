import Foundation

public struct AgentsSection: Identifiable, Hashable {
    public let id: String
    public let title: String
    public let rows: [AgentRowModel]

    public init(id: String, title: String, rows: [AgentRowModel]) {
        self.id = id
        self.title = title
        self.rows = rows
    }
}
