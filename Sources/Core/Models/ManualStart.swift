import Foundation

/// A Triage or Code run you asked for from a card menu.
nonisolated public struct ManualStart: Sendable, Hashable {
    public let repositoryID: String
    public let issueNumber: Int
    public let role: AgentRole

    public init(repositoryID: String, issueNumber: Int, role: AgentRole) {
        assert(
            role == .triage || role == .code,
            "Only Triage and Code can be started by hand"
        )
        self.repositoryID = repositoryID
        self.issueNumber = issueNumber
        self.role = role
    }
}
