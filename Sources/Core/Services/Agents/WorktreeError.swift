import Foundation

nonisolated public enum WorktreeError: Error, LocalizedError, Equatable {
    case gitFailed(String)
    case unpushedWork
    case notFound

    public var errorDescription: String? {
        switch self {
        case .gitFailed(let message):
            String(
                localized: "Error.WorktreeError.gitFailed",
                defaultValue: "Git failed: \(message)"
            )
        case .unpushedWork:
            String(
                localized: "Error.WorktreeError.unpushedWork",
                defaultValue: "This worktree has work that is not pushed."
            )
        case .notFound:
            String(
                localized: "Error.WorktreeError.notFound",
                defaultValue: "The worktree does not exist."
            )
        }
    }
}
