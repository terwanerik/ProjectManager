import Foundation

nonisolated public struct AgentRunRequest: Sendable, Hashable, Codable {
    public let run: AgentRun
    public let prompt: String
    public let worktree: URL
    public let settingsFile: URL
    public let resume: Bool
    public let timeLimit: Duration
    /// `<local folder>/.git`: a worktree commits into it.
    public let localGitDirectory: URL?

    public init(
        run: AgentRun,
        prompt: String,
        worktree: URL,
        settingsFile: URL,
        resume: Bool,
        timeLimit: Duration,
        localGitDirectory: URL? = nil
    ) {
        self.run = run
        self.prompt = prompt
        self.worktree = worktree
        self.settingsFile = settingsFile
        self.resume = resume
        self.timeLimit = timeLimit
        self.localGitDirectory = localGitDirectory
    }
}
