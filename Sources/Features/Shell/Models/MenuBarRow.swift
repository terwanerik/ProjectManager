import Foundation

public struct MenuBarRow: Identifiable, Equatable {
    public let id: String
    public let role: AgentRole
    public let isRunning: Bool
    public let heading: String
    public let detail: String
    public let caption: String
    /// Shows a running timer when set.
    public let startedAt: Date?
    public let isQuestion: Bool
    public let repositoryID: String

    public init(
        id: String,
        role: AgentRole,
        isRunning: Bool,
        heading: String,
        detail: String,
        caption: String,
        startedAt: Date?,
        isQuestion: Bool,
        repositoryID: String
    ) {
        self.id = id
        self.role = role
        self.isRunning = isRunning
        self.heading = heading
        self.detail = detail
        self.caption = caption
        self.startedAt = startedAt
        self.isQuestion = isQuestion
        self.repositoryID = repositoryID
    }
}
