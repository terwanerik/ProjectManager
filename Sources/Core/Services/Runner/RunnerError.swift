import Foundation

nonisolated public enum RunnerError: Error, LocalizedError, Equatable {
    case downloadFailed(String)
    case registrationFailed(String)
    case publicRepository
    case launchFailed(String)

    public var errorDescription: String? {
        switch self {
        case .downloadFailed(let message):
            String(
                localized: "Error.RunnerError.downloadFailed",
                defaultValue: "Could not download the runner: \(message)"
            )
        case .registrationFailed(let message):
            String(
                localized: "Error.RunnerError.registrationFailed",
                defaultValue: "Could not register the runner: \(message)"
            )
        case .publicRepository:
            String(
                localized: "Error.RunnerError.publicRepository",
                defaultValue: "Do not attach a runner to a public repository."
            )
        case .launchFailed(let message):
            String(
                localized: "Error.RunnerError.launchFailed",
                defaultValue: "Could not start the runner: \(message)"
            )
        }
    }
}
