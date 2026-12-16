import Foundation

nonisolated public enum ActionsError: Error, LocalizedError, Equatable {
    case notFound
    case http(Int)
    case notSignedIn
    case decoding(String)

    public var errorDescription: String? {
        switch self {
        case .notFound:
            String(
                localized: "Error.ActionsError.notFound",
                defaultValue: "GitHub Actions could not find that."
            )
        case .http(let code):
            String(
                localized: "Error.ActionsError.http",
                defaultValue: "GitHub Actions answered with status \(code)."
            )
        case .notSignedIn:
            String(
                localized: "Error.ActionsError.notSignedIn",
                defaultValue: "You are not signed in to GitHub."
            )
        case .decoding(let message):
            String(
                localized: "Error.ActionsError.decoding",
                defaultValue: "Could not read the answer: \(message)"
            )
        }
    }
}
