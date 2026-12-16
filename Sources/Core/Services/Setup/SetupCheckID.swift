nonisolated public enum SetupCheckID: String, Sendable, Hashable, CaseIterable {
    case commandLineTools
    case gitHubCLI
    case gitHubAuth
    case claudeCode
    case claudeAuth
    case jq
    case xcode
    case commitSigning
    case rex
}
