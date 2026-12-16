import Foundation

nonisolated public protocol AgentRunner: Sendable {
    func start(_ request: AgentRunRequest) async -> AsyncStream<AgentEvent>
    func stop(runID: UUID) async
}
