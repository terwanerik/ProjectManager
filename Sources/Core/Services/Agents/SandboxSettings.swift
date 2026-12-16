import Foundation

/// The per-run Claude Code settings: sandbox, deny rules and the path guard
/// hook. Key names follow TabBook's verified `issue-agent-settings.json`.
nonisolated public struct SandboxSettings: Sendable {
    /// dontAsk mode denies everything not allowed; the path guard keeps
    /// these in the worktree.
    public static let allowRules = ["Edit", "Write", "NotebookEdit"]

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
        "Bash(git push* HEAD:*)",
        "Bash(git push*--mirror*)",
        "Bash(git push*--delete*)",
        "Bash(git push --force*)",
        "Bash(xcodebuild*)",
        "Bash(open *)",
        "Bash(osascript *)",
        "Bash(mdfind*)",
        "Bash(mdls*)"
    ]

    public static let guardedTools =
        "Read|Edit|Write|MultiEdit|Glob|Grep|NotebookEdit|LSP"

    public init() {}

    /// `extraFolders` are readable and writable too: a worktree commits into
    /// its clone's `.git`, which lies outside the worktree.
    public func data(
        worktree: URL,
        guardScript: URL,
        buildScript: String? = nil,
        extraFolders: [URL] = [],
        unixSockets: [String] = [],
        userFolders: [String] = SandboxSettings.darwinUserFolders()
    ) throws -> Data {
        let extra = extraFolders.map(\.path)
        let caches = [
            "~/Library/Developer",
            "~/Library/Caches",
            "~/Library/org.swift.swiftpm"
        ]
        let allowRead = [
            "~/.gitconfig",
            "~/.gitignore",
            "~/.config/git",
            "~/.config/gh",
            "~/.ssh",
            "~/.gnupg"
        ] + caches + [worktree.path] + extra + userFolders
        let command = [
            "/bin/zsh",
            Self.shellQuoted(guardScript.path),
            Self.shellQuoted(worktree.path)
        ].joined(separator: " ")
        var sandbox: [String: Any] = [
            "enabled": true,
            "failIfUnavailable": true,
            "allowUnsandboxedCommands": false,
            "autoAllowBashIfSandboxed": true,
            "filesystem": [
                "denyRead": ["~/"],
                "allowRead": allowRead,
                "allowWrite": caches + [worktree.path] + extra + userFolders
            ],
            "network": [
                "allowedDomains": [
                    "github.com",
                    "*.github.com",
                    "*.githubusercontent.com"
                ],
                "strictAllowlist": true,
                "allowMachLookup": [
                    "com.apple.CoreSimulator.*",
                    "com.apple.trustd.agent",
                    "com.apple.trustd"
                ],
                "allowUnixSockets": unixSockets
            ],
            "credentials": [
                "files": [
                    ["path": "~/.gnupg/private-keys-v1.d", "mode": "deny"],
                    ["path": "~/.gnupg/openpgp-revocs.d", "mode": "deny"]
                ]
            ]
        ]
        // The wrapper runs unsandboxed so tests get what they need.
        if let buildScript {
            let quoted = Self.shellQuoted(buildScript)
            sandbox["excludedCommands"] = [
                buildScript, buildScript + " *", quoted, quoted + " *"
            ]
        }
        let settings: [String: Any] = [
            "sandbox": sandbox,
            "permissions": [
                "allow": Self.allowRules,
                "deny": Self.denyRules
            ],
            "hooks": [
                "PreToolUse": [
                    [
                        "matcher": Self.guardedTools,
                        "hooks": [["type": "command", "command": command]]
                    ]
                ]
            ]
        ]
        return try JSONSerialization.data(
            withJSONObject: settings,
            options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        )
    }

    public func write(
        to file: URL,
        worktree: URL,
        guardScript: URL,
        buildScript: String? = nil,
        extraFolders: [URL] = [],
        unixSockets: [String] = [],
        userFolders: [String] = SandboxSettings.darwinUserFolders()
    ) throws {
        let data = try data(
            worktree: worktree,
            guardScript: guardScript,
            buildScript: buildScript,
            extraFolders: extraFolders,
            unixSockets: unixSockets,
            userFolders: userFolders
        )
        try FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try data.write(to: file, options: .atomic)
    }

    /// DARWIN_USER_TEMP_DIR and DARWIN_USER_CACHE_DIR, which tools such as
    /// the TLS stack use.
    public static func darwinUserFolders() -> [String] {
        var folders = [FileManager.default.temporaryDirectory.path]
        var buffer = [CChar](repeating: 0, count: Int(PATH_MAX))
        if confstr(_CS_DARWIN_USER_CACHE_DIR, &buffer, buffer.count) > 0 {
            let bytes = buffer.prefix { $0 != 0 }
                .map { UInt8(bitPattern: $0) }
            folders.append(String(decoding: bytes, as: UTF8.self))
        }
        return folders.map { $0.hasSuffix("/") ? String($0.dropLast()) : $0 }
    }

    private static func shellQuoted(_ path: String) -> String {
        ShellQuoting.quoted(path)
    }
}
