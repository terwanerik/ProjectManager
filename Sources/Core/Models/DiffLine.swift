nonisolated public struct DiffLine: Sendable, Hashable, Codable, Identifiable {
    public let id: Int
    public let kind: DiffLineKind
    public let text: String

    public init(
        id: Int,
        kind: DiffLineKind,
        text: String
    ) {
        self.id = id
        self.kind = kind
        self.text = text
    }
}
