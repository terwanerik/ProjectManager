public actor MockRunnerService: RunnerService {
    public var states: [String: RunnerState]
    public var error: RunnerError?
    public private(set) var calls: [String] = []

    public init(states: [String: RunnerState] = [:]) {
        self.states = states
    }

    public func setState(_ state: RunnerState, for repositoryID: String) {
        states[repositoryID] = state
    }
    public func setError(_ error: RunnerError?) { self.error = error }

    public func state(for repository: Repository) async -> RunnerState {
        calls.append("state \(repository.id)")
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
