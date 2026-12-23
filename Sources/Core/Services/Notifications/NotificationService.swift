nonisolated public protocol NotificationService: Sendable {
    /// Asks for permission once; returns whether alerts and badges are allowed.
    func requestAuthorization() async -> Bool
    /// Tells the user an issue is blocked and waiting for them.
    func notify(
        blockedIssue: Issue,
        repositoryID: String,
        repositoryName: String
    ) async
    /// The Dock badge; 0 clears it.
    func setBadge(_ count: Int) async
}
