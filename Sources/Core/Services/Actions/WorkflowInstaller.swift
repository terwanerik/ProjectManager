import Foundation

/// Proposes workflow files in a pull request. It never merges: merging is
/// the user's approval.
nonisolated public protocol WorkflowInstaller: Sendable {
    /// `files` maps a path to its contents. Returns the pull request's URL.
    func install(
        _ files: [String: String],
        in repository: Repository
    ) async throws(GitHubError) -> URL
}
