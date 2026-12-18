/// Whether GitHub can merge a pull request into its base branch.
nonisolated public enum MergeableState: String, Sendable, Hashable, Codable {
    case mergeable
    case conflicting
    /// GitHub is still working it out, or did not say.
    case unknown
}
