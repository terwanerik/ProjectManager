nonisolated public protocol UsageService: Sendable {
    func fetch() async throws(UsageError) -> ClaudeUsage
}
