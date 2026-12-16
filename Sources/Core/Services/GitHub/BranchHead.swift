nonisolated public struct BranchHead: Sendable, Hashable {
    public let name: String
    public let sha: String

    public init(
        name: String,
        sha: String
    ) {
        self.name = name
        self.sha = sha
    }
}
