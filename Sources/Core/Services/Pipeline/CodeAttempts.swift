import Foundation

/// The attempt limit counts the Code runs since the user's last input.
nonisolated public enum CodeAttempts {
    /// Code runs of `issue` started at or after the newest comment or review
    /// feedback by an allowed user that is not from an agent; all of them
    /// when there is no such input. `runs` are the repository's runs.
    public static func count(
        runs: [AgentRun],
        issue: Int,
        comments: [Comment],
        feedback: [Comment],
        allowedUsers: Set<String>
    ) -> Int {
        let allowed = Set(allowedUsers.map { $0.lowercased() })
        let lastInput = (comments + feedback)
            .filter {
                !$0.isFromAgent && allowed.contains($0.author.lowercased())
            }
            .map(\.createdAt)
            .max()
        return runs.filter { run in
            guard run.role == .code, run.issueNumber == issue else {
                return false
            }
            guard let lastInput else { return true }
            return run.startedAt >= lastInput
        }.count
    }
}
