import Foundation

nonisolated public enum AgentError: Error, LocalizedError, Equatable {
    case claudeNotFound
    case launchFailed(String)
    case alreadyRunning
    case sessionFailed

    public var errorDescription: String? {
        switch self {
        case .claudeNotFound:
            String(
                localized: "Error.AgentError.claudeNotFound",
                defaultValue: "Could not find the claude command."
            )
        case .launchFailed(let message):
            String(
                localized: "Error.AgentError.launchFailed",
                defaultValue: "Could not start the agent: \(message)"
            )
        case .alreadyRunning:
            String(
                localized: "Error.AgentError.alreadyRunning",
                defaultValue: "An agent is already working on this issue."
            )
        case .sessionFailed:
            String(
                localized: "Error.AgentError.sessionFailed",
                defaultValue: "Claude reported the session as failed."
            )
        }
    }
}
