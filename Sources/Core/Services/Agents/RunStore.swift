nonisolated public protocol RunStore: Sendable {
    func load() async throws(RunStoreError) -> [AgentRun]
    func save(_ runs: [AgentRun]) async throws(RunStoreError)
}
