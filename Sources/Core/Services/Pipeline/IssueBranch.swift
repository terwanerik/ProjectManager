/// The branch the app works on for an issue.
nonisolated public enum IssueBranch {
    public static let prefix = "pm/issue-"

    public static func name(for issue: Int) -> String {
        "\(prefix)\(issue)"
    }

    /// The issue a `pm/issue-<n>` branch belongs to.
    public static func issue(from branch: String) -> Int? {
        guard branch.hasPrefix(prefix) else { return nil }
        return Int(branch.dropFirst(prefix.count))
    }
}
