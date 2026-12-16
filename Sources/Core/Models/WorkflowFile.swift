nonisolated public struct WorkflowFile: Sendable, Hashable, Codable,
    Identifiable
{
    public let path: String
    public let name: String
    public let isManaged: Bool

    public var id: String { path }

    public init(
        path: String,
        name: String,
        isManaged: Bool
    ) {
        self.path = path
        self.name = name
        self.isManaged = isManaged
    }
}
