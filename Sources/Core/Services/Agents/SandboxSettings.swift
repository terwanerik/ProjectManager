import Foundation

/// The per-run Claude Code settings: permission allow and deny rules.
nonisolated public struct SandboxSettings: Sendable {
    /// dontAsk mode denies everything not allowed; deny rules still win.
    public static let allowRules = [
        "Bash", "Edit", "Write", "NotebookEdit", "WebFetch", "WebSearch",
        // The canvas (claude.ai artifacts) connector: agents publish there.
        "mcp__claude-artifacts"
    ]

    /// Background jobs stage files in their job folder or /tmp before
    /// publishing.
    public static let scratchDirectories = [
        "~/.claude/jobs", "/tmp", "/private/tmp"
    ]

    public static let denyRules = [
        "Bash(gh pr merge*)",
        "Bash(gh issue close*)",
        "Bash(gh issue edit* --add-assignee*)",
        "Bash(gh pr edit* --add-assignee*)",
        "Bash(gh api*merge*)",
        "Bash(gh pr close*)",
        "Bash(gh issue reopen*)",
        "Bash(gh api*)",
        "Bash(gh *--assignee*)",
        "Bash(gh *--add-assignee*)",
        "Bash(curl*)",
        "Bash(wget*)",
        "Bash(git push*:main*)",
        "Bash(git push*:master*)",
        "Bash(git push*origin main*)",
        "Bash(git push*origin master*)",
        "Bash(git push*:refs/heads/main*)",
        "Bash(git push*:refs/heads/master*)",
        "Bash(git push*--all*)",
        "Bash(git push*HEAD:main*)",
        "Bash(git push*HEAD:master*)",
        "Bash(git push*--mirror*)",
        "Bash(git push*--delete*)",
        "Bash(git push --force*)",
        "Bash(open *)",
        "Bash(osascript *)",
        "Bash(mdfind*)",
        "Bash(mdls*)",
        "mcp__claude-artifacts__delete_artifact"
    ]

    public init() {}

    public func data() throws -> Data {
        let settings: [String: Any] = [
            "permissions": [
                "allow": Self.allowRules,
                "deny": Self.denyRules,
                "additionalDirectories": Self.scratchDirectories
            ]
        ]
        return try JSONSerialization.data(
            withJSONObject: settings,
            options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        )
    }

    public func write(to file: URL) throws {
        try FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try data().write(to: file, options: .atomic)
    }
}
