import Foundation

nonisolated public enum ProcessError: Error, LocalizedError, Equatable {
    case launchFailed(String)
    case nonZeroExit(Int32, String)
    case notFound(String)

    public var errorDescription: String? {
        switch self {
        case .launchFailed(let message):
            String(
                localized: "Error.ProcessError.launchFailed",
                defaultValue: "Could not start the process: \(message)"
            )
        case .nonZeroExit(let status, let message):
            String(
                localized: "Error.ProcessError.nonZeroExit",
                defaultValue: "The process exited with \(Int(status)): \(message)"
            )
        case .notFound(let name):
            String(
                localized: "Error.ProcessError.notFound",
                defaultValue: "Could not find \(name)."
            )
        }
    }
}
