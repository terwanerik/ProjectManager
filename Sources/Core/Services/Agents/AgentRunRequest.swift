import Foundation

nonisolated public struct AgentRunRequest: Sendable, Hashable, Codable {
    public let run: AgentRun
    public let prompt: String
    public let worktree: URL
    public let settingsFile: URL
    public let resume: Bool
    public let timeLimit: Duration

    public init(
        run: AgentRun,
        prompt: String,
        worktree: URL,
        settingsFile: URL,
        resume: Bool,
        timeLimit: Duration
    ) {
        self.run = run
        self.prompt = prompt
        self.worktree = worktree
        self.settingsFile = settingsFile
        self.resume = resume
        self.timeLimit = timeLimit
    }
}
