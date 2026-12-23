import Foundation

/// What one sweep of a repository's local leftovers did.
nonisolated public struct WorktreeSweep: Sendable, Hashable {
    /// Issues whose leftovers were all removed.
    public var removed: [Int]
    /// Issues kept because something still holds work not on the base.
    public var kept: [Int]

    public init(removed: [Int] = [], kept: [Int] = []) {
        self.removed = removed
        self.kept = kept
    }
}
