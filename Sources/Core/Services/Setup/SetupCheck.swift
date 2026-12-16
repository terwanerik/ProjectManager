nonisolated public struct SetupCheck: Sendable, Hashable, Identifiable {
    public let id: SetupCheckID
    public let title: String
    /// One line: why the app needs it.
    public let purpose: String
    public let isRequired: Bool
    public let status: SetupStatus
    /// Nil when the status is ok or not applicable.
    public let fix: SetupFix?

    public init(
        id: SetupCheckID,
        title: String,
        purpose: String,
        isRequired: Bool,
        status: SetupStatus,
        fix: SetupFix? = nil
    ) {
        self.id = id
        self.title = title
        self.purpose = purpose
        self.isRequired = isRequired
        self.status = status
        self.fix = fix
    }
}
