nonisolated public protocol SetupService: Sendable {
    /// One result per `SetupCheckID`, in `allCases` order.
    func runChecks() async -> [SetupCheck]
}
