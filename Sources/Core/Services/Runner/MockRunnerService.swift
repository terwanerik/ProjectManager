public actor MockRunnerService: RunnerService {
    public var states: [String: RunnerState]
    public var error: RunnerError?
    public private(set) var calls: [String] = []
    /// Answers `state(for:)` in order before falling back to `states`.
    private var script: [String: [RunnerState]] = [:]

    public init(states: [String: RunnerState] = [:]) {
        self.states = states
    }

    public func setState(_ state: RunnerState, for repositoryID: String) {
        states[repositoryID] = state
    }
    public func setScript(_ states: [RunnerState], for repositoryID: String) {
        script[repositoryID] = states
    }
    public func setError(_ error: RunnerError?) { self.error = error }

    public func state(for repository: Repository) async -> RunnerState {
        calls.append("state \(repository.id)")
        if var queue = script[repository.id], !queue.isEmpty {
            let next = queue.removeFirst()
            script[repository.id] = queue
            return next
        }
        return states[repository.id] ?? .notInstalled
    }

    public func install(for repository: Repository) async throws(RunnerError) {
        calls.append("install \(repository.id)")
        if let error { throw error }
        states[repository.id] = .idle
    }

    public func start(for repository: Repository) async throws(RunnerError) {
        calls.append("start \(repository.id)")
        if let error { throw error }
        states[repository.id] = .idle
    }

    public func ensureRunning(
        for repository: Repository
    ) async throws(RunnerError) {
        calls.append("ensureRunning \(repository.id)")
        if let error { throw error }
        states[repository.id] = .idle
    }

    public func stop(for repository: Repository) async {
        calls.append("stop \(repository.id)")
        states[repository.id] = .offline
    }

    public func restart(for repository: Repository) async throws(RunnerError) {
        calls.append("restart \(repository.id)")
        if let error { throw error }
        states[repository.id] = .idle
    }
}
