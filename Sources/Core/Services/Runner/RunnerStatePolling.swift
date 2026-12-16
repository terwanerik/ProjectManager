import Foundation

extension Workspace {
    /// Reads the runner state, and while it is still `.offline` (a service
    /// that was just started needs a moment to register) polls again every
    /// `interval`, up to `limit` times. Every result lands in
    /// `runnerStates`.
    public func pollRunnerState(
        for repository: Repository,
        using runner: any RunnerService,
        interval: Duration,
        limit: Int
    ) async {
        runnerStates[repository.id] = await runner.state(for: repository)
        var polls = 0
        while runnerStates[repository.id] == .offline, polls < limit {
            polls += 1
            do {
                try await Task.sleep(for: interval)
            } catch {
                return
            }
            runnerStates[repository.id] = await runner.state(
                for: repository
            )
        }
    }
}
