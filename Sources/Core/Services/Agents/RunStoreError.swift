import Foundation

nonisolated public enum RunStoreError: Error, LocalizedError, Equatable {
    case readFailed(String)
    case writeFailed(String)

    public var errorDescription: String? {
        switch self {
        case .readFailed(let message):
            String(
                localized: "Error.RunStoreError.readFailed",
                defaultValue: "Could not read the run history: \(message)"
            )
        case .writeFailed(let message):
            String(
                localized: "Error.RunStoreError.writeFailed",
                defaultValue: "Could not save the run history: \(message)"
            )
        }
    }
}
