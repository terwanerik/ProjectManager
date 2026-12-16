nonisolated public protocol RunnerService: Sendable {
    func state(for repository: Repository) async -> RunnerState
    func install(for repository: Repository) async throws(RunnerError)
    func start(for repository: Repository) async throws(RunnerError)
    /// Installs when needed, then starts unless already supervised.
    func ensureRunning(for repository: Repository) async throws(RunnerError)
    func stop(for repository: Repository) async
    func restart(for repository: Repository) async throws(RunnerError)
}
