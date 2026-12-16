import Foundation

nonisolated public struct LocalRepository: Sendable, Hashable {
    public let root: URL
    /// "owner/name"
    public let gitHubID: String

    public init(root: URL, gitHubID: String) {
        self.root = root
        self.gitHubID = gitHubID
    }
}

nonisolated public protocol LocalRepositoryService: Sendable {
    func inspect(
        _ folder: URL
    ) async throws(LocalRepositoryError) -> LocalRepository
}

nonisolated public enum LocalRepositoryError: Error, LocalizedError,
    Equatable
{
    case notARepository
    case noGitHubRemote
    case gitFailed(String)

    public var errorDescription: String? {
        switch self {
        case .notARepository:
            String(
                localized: "Repositories.Folder.NotARepository",
                defaultValue: "This folder is not a git repository."
            )
        case .noGitHubRemote:
            String(
                localized: "Repositories.Folder.NoGitHubRemote",
                defaultValue: "This repository has no GitHub remote."
            )
        case .gitFailed(let message):
            String(
                localized: "Repositories.Folder.GitFailed",
                defaultValue: "git failed: \(message)"
            )
        }
    }
}
