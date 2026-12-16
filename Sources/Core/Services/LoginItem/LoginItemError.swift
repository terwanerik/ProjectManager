import Foundation

nonisolated public enum LoginItemError: Error, LocalizedError, Equatable {
    case failed(String)

    public var errorDescription: String? {
        switch self {
        case .failed(let message):
            String(
                localized: "Error.LoginItemError.failed",
                defaultValue: "Could not change the login item: \(message)"
            )
        }
    }
}
