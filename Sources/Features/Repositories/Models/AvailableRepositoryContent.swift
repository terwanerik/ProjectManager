import Foundation

/// One repository that can be added.
nonisolated public struct AvailableRepositoryContent: Sendable, Hashable,
    Identifiable
{
    public let repository: Repository
    /// "Private" or "Public".
    public let visibility: String

    public var id: String { repository.id }

    public init(repository: Repository, visibility: String) {
        self.repository = repository
        self.visibility = visibility
    }
}
