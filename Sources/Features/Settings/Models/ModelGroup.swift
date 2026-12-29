nonisolated public struct ModelGroup: Sendable, Hashable, Identifiable {
    public let id: String
    public let title: String
    public let choices: [ModelChoice]

    public init(id: String, title: String, choices: [ModelChoice]) {
        self.id = id
        self.title = title
        self.choices = choices
    }
}
