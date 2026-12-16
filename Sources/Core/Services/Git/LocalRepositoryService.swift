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
    /// The build and test commands for the folder's top-level build system.
    func detectCommands(
        in folder: URL
    ) async throws(LocalRepositoryError) -> VerifyCommands
}

nonisolated public enum LocalRepositoryError: Error, LocalizedError,
    Equatable
{
    case notARepository
    case noGitHubRemote
    case noBuildSystem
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
        case .noBuildSystem:
            String(
                localized: "Repositories.Folder.NoBuildSystem",
                defaultValue: """
                    No Xcode project or Swift package found in this folder.
                    """
            )
        case .gitFailed(let message):
            String(
                localized: "Repositories.Folder.GitFailed",
                defaultValue: "git failed: \(message)"
            )
        }
    }
}
