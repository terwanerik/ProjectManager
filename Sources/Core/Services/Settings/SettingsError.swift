import Foundation

nonisolated public enum SettingsError: Error, LocalizedError, Equatable {
    case readFailed(String)
    case writeFailed(String)
    case noProposal

    public var errorDescription: String? {
        switch self {
        case .readFailed(let message):
            String(
                localized: "Error.SettingsError.readFailed",
                defaultValue: "Could not read the settings: \(message)"
            )
        case .writeFailed(let message):
            String(
                localized: "Error.SettingsError.writeFailed",
                defaultValue: "Could not save the settings: \(message)"
            )
        case .noProposal:
            String(
                localized: "Error.SettingsError.noProposal",
                defaultValue: "There is no proposed change."
            )
        }
    }
}
