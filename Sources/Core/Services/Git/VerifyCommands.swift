nonisolated public struct VerifyCommands: Sendable, Hashable {
    public let build: String
    public let test: String

    public init(
        build: String,
        test: String
    ) {
        self.build = build
        self.test = test
    }
}
