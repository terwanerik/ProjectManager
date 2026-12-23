import Foundation

/// A group of stacked Todo issues, as the "Add to group" menu lists it.
nonisolated public struct BoardGroupContent: Sendable, Hashable, Identifiable {
    public let id: UUID
    public let name: String
    public let count: Int

    public init(id: UUID, name: String, count: Int) {
        self.id = id
        self.name = name
        self.count = count
    }
}
