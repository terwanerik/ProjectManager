nonisolated public protocol LoginItemService: Sendable {
    var isEnabled: Bool { get async }
    func setEnabled(_ enabled: Bool) async throws(LoginItemError)
}
