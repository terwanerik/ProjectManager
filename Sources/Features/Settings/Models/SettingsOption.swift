nonisolated public struct SettingsOption: Sendable, Hashable, Identifiable {
    public let value: Int
    public let title: String

    public var id: Int { value }

    public init(value: Int, title: String) {
        self.value = value
        self.title = title
    }
}
