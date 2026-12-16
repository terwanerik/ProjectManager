import Foundation

public actor MockAgentRunner: AgentRunner {
    /// Events every `start` yields, in order, before the stream ends.
    public var events: [AgentEvent]
    public private(set) var calls: [String] = []

    public init(
        events: [AgentEvent] = [
            .started(sessionID: UUID()),
            .finished(
                AgentOutcome(
                    exitCode: 0,
                    resultText: "Done.",
                    costUSD: nil,
                    timedOut: false
                )
            )
        ]
    ) {
        self.events = events
    }

    public func setEvents(_ events: [AgentEvent]) {
        self.events = events
    }

    public func start(
        _ request: AgentRunRequest
    ) async -> AsyncStream<AgentEvent> {
        calls.append("start \(request.run.id)")
        let events = events
        return AsyncStream { continuation in
            for event in events { continuation.yield(event) }
            continuation.finish()
        }
    }

    public func stop(runID: UUID) async {
        calls.append("stop \(runID)")
    }
}
