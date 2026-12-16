import Foundation

nonisolated public enum GitHubError: Error, LocalizedError, Equatable {
    case notSignedIn
    case rateLimited(until: Date)
    case offline
    case notFound
    case workflowScopeMissing
    case statusUnavailable
    case http(Int)
    case decoding(String)

    public var errorDescription: String? {
        switch self {
        case .notSignedIn:
            String(
                localized: "Error.GitHubError.notSignedIn",
                defaultValue: "You are not signed in to GitHub."
            )
        case .rateLimited(let until):
            String(
                localized: "Error.GitHubError.rateLimited",
                defaultValue: "Rate limit reached until \(Self.time(until))."
            )
        case .offline:
            String(
                localized: "Error.GitHubError.offline",
                defaultValue: "You are offline."
            )
        case .notFound:
            String(
                localized: "Error.GitHubError.notFound",
                defaultValue: "GitHub could not find that."
            )
        case .workflowScopeMissing:
            String(
                localized: "Error.GitHubError.workflowScopeMissing",
                defaultValue: "GitHub refused to write the workflow files. Run gh auth refresh --scopes workflow, then try again."
            )
        case .statusUnavailable:
            String(
                localized: "Error.GitHubError.statusUnavailable",
                defaultValue: "Issue statuses are not available here."
            )
        case .http(let code):
            String(
                localized: "Error.GitHubError.http",
                defaultValue: "GitHub answered with status \(code)."
            )
        case .decoding(let message):
            String(
                localized: "Error.GitHubError.decoding",
                defaultValue: "Could not read GitHub's answer: \(message)"
            )
        }
    }

    private static func time(_ date: Date) -> String {
        date.formatted(date: .omitted, time: .shortened)
    }
}
