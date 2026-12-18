import Foundation

nonisolated public enum RunStoreError: Error, LocalizedError, Equatable {
    /// The file was moved to `backup`; nil when that failed too.
    case unreadable(backup: String?)
    case writeFailed(String)

    public var errorDescription: String? {
        switch self {
        case .unreadable(let backup):
            if let backup {
                String(
                    localized: "Error.RunStoreError.unreadable",
                    defaultValue: """
                        The run history could not be read. It was kept \
                        as \(backup).
                        """
                )
            } else {
                String(
                    localized: "Error.RunStoreError.unreadableNotMoved",
                    defaultValue: """
                        The run history could not be read, and the file \
                        could not be moved aside.
                        """
                )
            }
        case .writeFailed(let message):
            String(
                localized: "Error.RunStoreError.writeFailed",
                defaultValue: "Could not save the run history: \(message)"
            )
        }
    }
}
