public actor MockRunStore: RunStore {
    public var runs: [AgentRun]
    public var error: RunStoreError?
    public private(set) var calls: [String] = []

    public init(runs: [AgentRun] = []) {
        self.runs = runs
    }

    public func setRuns(_ runs: [AgentRun]) { self.runs = runs }
    public func setError(_ error: RunStoreError?) { self.error = error }

    public func load() async throws(RunStoreError) -> [AgentRun] {
        calls.append("load")
        if let error { throw error }
        return runs
    }

    public func save(_ runs: [AgentRun]) async throws(RunStoreError) {
        calls.append("save \(runs.count)")
        if let error { throw error }
        self.runs = runs
    }
}
