import Foundation

/// Merges the comments held locally with a fresh fetch from GitHub.
nonisolated public enum CommentMerge {
    public struct Result: Sendable, Equatable {
        public let comments: [Comment]
        /// True when a local comment newer than every fetched one was kept
        /// because the fetch lacks it.
        public let hasPending: Bool
    }

    /// The fetch wins. A local comment missing from it is kept only when it
    /// is newer than everything fetched (posted, not yet listed); an older
    /// one was deleted on GitHub.
    public static func merge(
        local: [Comment],
        fetched: [Comment]
    ) -> Result {
        let fetchedIDs = Set(fetched.map(\.id))
        let newest = fetched.map(\.createdAt).max() ?? .distantPast
        let pending = local.filter {
            !fetchedIDs.contains($0.id) && $0.createdAt > newest
        }
        var seen: Set<Int> = []
        let unique = (fetched + pending).filter { seen.insert($0.id).inserted }
        let sorted = unique.enumerated().sorted {
            if $0.element.createdAt != $1.element.createdAt {
                return $0.element.createdAt < $1.element.createdAt
            }
            return $0.offset < $1.offset
        }.map(\.element)
        return Result(comments: sorted, hasPending: !pending.isEmpty)
    }
}
