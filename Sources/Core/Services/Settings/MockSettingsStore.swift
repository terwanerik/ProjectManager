public actor MockSettingsStore: SettingsStore {
    public var settings: AppSettings
    public var proposalValue: AppSettings?
    public var error: SettingsError?
    public private(set) var calls: [String] = []

    public init(
        settings: AppSettings = .defaults,
        proposal: AppSettings? = nil
    ) {
        self.settings = settings
        self.proposalValue = proposal
    }

    public func setSettings(_ settings: AppSettings) {
        self.settings = settings
    }
    public func setProposal(_ proposal: AppSettings?) {
        proposalValue = proposal
    }
    public func setError(_ error: SettingsError?) { self.error = error }

    public func load() async throws(SettingsError) -> AppSettings {
        calls.append("load")
        if let error { throw error }
        return settings
    }

    public func save(_ settings: AppSettings) async throws(SettingsError) {
        calls.append("save")
        if let error { throw error }
        self.settings = settings
    }

    public func proposal() async -> AppSettings? {
        calls.append("proposal")
        return proposalValue
    }

    public func proposals() async -> AsyncStream<AppSettings?> {
        calls.append("proposals")
        let current = proposalValue
        return AsyncStream { continuation in
            continuation.yield(current)
            continuation.finish()
        }
    }

    public func applyProposal() async throws(SettingsError) {
        calls.append("applyProposal")
        if let error { throw error }
        guard let proposalValue else { throw .noProposal }
        settings = proposalValue
        self.proposalValue = nil
    }

    public func discardProposal() async throws(SettingsError) {
        calls.append("discardProposal")
        if let error { throw error }
        proposalValue = nil
    }
}
