nonisolated public struct Repository: Sendable, Hashable, Codable,
    Identifiable
{
    public let id: String
    public let owner: String
    public let name: String
    public let isPrivate: Bool
    public let defaultBranch: String

    public init(
        id: String,
        owner: String,
        name: String,
        isPrivate: Bool,
        defaultBranch: String
    ) {
        self.id = id
        self.owner = owner
        self.name = name
        self.isPrivate = isPrivate
        self.defaultBranch = defaultBranch
    }
}
