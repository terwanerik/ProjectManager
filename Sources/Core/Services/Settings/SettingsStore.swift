nonisolated public protocol SettingsStore: Sendable {
    func load() async throws(SettingsError) -> AppSettings
    func save(_ settings: AppSettings) async throws(SettingsError)
    /// The coordinator writes `settings.proposed.json`, never settings.json.
    func proposal() async -> AppSettings?
    func proposals() async -> AsyncStream<AppSettings?>
    func applyProposal() async throws(SettingsError)
    func discardProposal() async throws(SettingsError)
}
