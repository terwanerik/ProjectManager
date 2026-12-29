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
    /// Shown instead of the running timer, so previews don't change.
    public let frozenElapsed: String?
    public let isBlocked: Bool
    public let repositoryID: String

    public init(
        id: String,
        role: AgentRole,
        isRunning: Bool,
        heading: String,
        detail: String,
        caption: String,
        startedAt: Date?,
        isBlocked: Bool,
        repositoryID: String,
        frozenElapsed: String? = nil
    ) {
        self.id = id
        self.role = role
        self.isRunning = isRunning
        self.heading = heading
        self.detail = detail
        self.caption = caption
        self.startedAt = startedAt
        self.frozenElapsed = frozenElapsed
        self.isBlocked = isBlocked
        self.repositoryID = repositoryID
    }
}
