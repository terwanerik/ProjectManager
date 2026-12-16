nonisolated public protocol TokenProvider: Sendable {
    /// The v1 source is `gh auth token`.
    func token() async throws(GitHubError) -> String
}
