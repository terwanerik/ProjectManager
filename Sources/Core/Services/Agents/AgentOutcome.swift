nonisolated public struct AgentOutcome: Sendable, Hashable, Codable {
    public let exitCode: Int32
    public let resultText: String
    public let costUSD: Double?
    public let timedOut: Bool

    public init(
        exitCode: Int32,
        resultText: String,
        costUSD: Double?,
        timedOut: Bool
    ) {
        self.exitCode = exitCode
        self.resultText = resultText
        self.costUSD = costUSD
        self.timedOut = timedOut
    }
}
