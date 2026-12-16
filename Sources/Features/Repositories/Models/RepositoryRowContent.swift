import Foundation

/// One tracked repository in the table.
nonisolated public struct RepositoryRowContent: Sendable, Hashable,
    Identifiable
{
    public let repository: Repository
    public let openIssues: Int
    public let runningAgents: Int
    public let questions: Int
    /// The runner state in words.
    public let runner: String
    /// True until the repository's first sync has finished.
    public let isLoading: Bool

    public var id: String { repository.id }

    public init(
        repository: Repository,
        openIssues: Int,
        runningAgents: Int,
        questions: Int,
        runner: String,
        isLoading: Bool = false
    ) {
        self.repository = repository
        self.openIssues = openIssues
        self.runningAgents = runningAgents
        self.questions = questions
        self.runner = runner
        self.isLoading = isLoading
    }
}
