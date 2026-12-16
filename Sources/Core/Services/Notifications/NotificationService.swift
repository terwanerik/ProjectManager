nonisolated public protocol NotificationService: Sendable {
    /// Asks for permission once; returns whether alerts and badges are allowed.
    func requestAuthorization() async -> Bool
    func notify(question: Question, repositoryName: String) async
    /// The Dock badge; 0 clears it.
    func setBadge(_ count: Int) async
}
