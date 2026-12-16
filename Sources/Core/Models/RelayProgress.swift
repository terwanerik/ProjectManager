nonisolated public struct RelayProgress: Sendable, Hashable, Codable {
    public var states: [AgentRole: StageState] = [:]

    public init(
        states: [AgentRole: StageState] = [:]
    ) {
        self.states = states
    }

    public func state(of role: AgentRole) -> StageState {
        states[role] ?? .pending
    }
}
