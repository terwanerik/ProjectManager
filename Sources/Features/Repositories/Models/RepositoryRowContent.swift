import Foundation

/// One tracked repository in the grid.
nonisolated public struct RepositoryRowContent: Sendable, Hashable,
    Identifiable
{
    public let repository: Repository
    public let openIssues: Int
    public let runningAgents: Int
    public let blocked: Int
    /// True until the repository's first sync has finished.
    public let isLoading: Bool

    public var id: String { repository.id }

    public init(
        repository: Repository,
        openIssues: Int,
        runningAgents: Int,
        blocked: Int,
        isLoading: Bool = false
    ) {
        self.repository = repository
        self.openIssues = openIssues
        self.runningAgents = runningAgents
        self.blocked = blocked
        self.isLoading = isLoading
    }
}
