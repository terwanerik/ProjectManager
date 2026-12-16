nonisolated public struct Repository: Sendable, Hashable, Codable,
    Identifiable
{
    public let id: String
    public let owner: String
    public let name: String
    public let isPrivate: Bool
    public let defaultBranch: String
    /// Built from settings before GitHub answered; `defaultBranch` is a
    /// guess, so the pipeline must not act on it.
    public let isPlaceholder: Bool

    public init(
        id: String,
        owner: String,
        name: String,
        isPrivate: Bool,
        defaultBranch: String,
        isPlaceholder: Bool = false
    ) {
        self.id = id
        self.owner = owner
        self.name = name
        self.isPrivate = isPrivate
        self.defaultBranch = defaultBranch
        self.isPlaceholder = isPlaceholder
    }
}
