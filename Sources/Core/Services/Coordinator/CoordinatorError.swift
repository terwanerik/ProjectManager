import Foundation

nonisolated public enum CoordinatorError: Error, LocalizedError, Equatable {
    case rexUnavailable
    case sessionMissing
    case sendFailed(String)

    public var errorDescription: String? {
        switch self {
        case .rexUnavailable:
            String(
                localized: "Error.CoordinatorError.rexUnavailable",
                defaultValue: "Rex is not available."
            )
        case .sessionMissing:
            String(
                localized: "Error.CoordinatorError.sessionMissing",
                defaultValue: "The coordinator session is not running."
            )
        case .sendFailed(let message):
            String(
                localized: "Error.CoordinatorError.sendFailed",
                defaultValue: "Could not send the message: \(message)"
            )
        }
    }
}
