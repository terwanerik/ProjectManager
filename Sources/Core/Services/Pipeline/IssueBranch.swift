/// The branch the app works on for an issue.
nonisolated public enum IssueBranch {
    public static let prefix = "pm/issue-"

    public static func name(for issue: Int) -> String {
        "\(prefix)\(issue)"
    }
}
