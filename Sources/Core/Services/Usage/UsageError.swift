import Foundation

nonisolated public enum UsageError: Error, LocalizedError, Equatable {
    case unavailable
    case unreadable(String)
    case process(String)

    public var errorDescription: String? {
        switch self {
        case .unavailable:
            String(
                localized: "Error.UsageError.unavailable",
                defaultValue: "Usage is not available for this login"
            )
        case .unreadable(let output):
            String(
                localized: "Error.UsageError.unreadable",
                defaultValue: "Could not read the usage: \(output)"
            )
        case .process(let message):
            String(
                localized: "Error.UsageError.process",
                defaultValue: "Could not run claude: \(message)"
            )
        }
    }
}
