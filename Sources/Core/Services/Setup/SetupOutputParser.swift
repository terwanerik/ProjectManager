import Foundation
import OSLog

/// Turns tool output into a status and fix. Pure, so tests need no processes.
nonisolated public enum SetupOutputParser {
    public typealias Outcome = (status: SetupStatus, fix: SetupFix?)

    public static let requiredScopes = ["repo", "workflow"]

    private static let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "App",
        category: "SetupOutputParser"
    )

    private struct UserDTO: Decodable {
        let login: String
    }

    private struct ClaudeAuthDTO: Decodable {
        let loggedIn: Bool
        let authMethod: String?
    }

    public static func firstLine(_ text: String) -> String {
        text.split(whereSeparator: \.isNewline).first
            .map { String($0).trimmingCharacters(in: .whitespaces) } ?? ""
    }

    /// Nil when the header is absent (fine-grained and app tokens).
    public static func parseScopes(_ response: String) -> [String]? {
        let prefix = "x-oauth-scopes:"
        for line in response.split(whereSeparator: \.isNewline) {
            guard line.lowercased().hasPrefix(prefix) else { continue }
            return line.dropFirst(prefix.count)
                .split(separator: ",")
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
        }
        return nil
    }

    /// Reads `login` from the JSON body after the header block.
    public static func parseLogin(_ response: String) -> String? {
        let normalized = response.replacingOccurrences(of: "\r\n", with: "\n")
        guard let range = normalized.range(of: "\n\n") else { return nil }
        let body = normalized[range.upperBound...]
        do {
            return try JSONDecoder().decode(
                UserDTO.self,
                from: Data(body.utf8)
            ).login
        } catch {
            logger.error("User response not decodable")
            return nil
        }
    }

    public static func gitHubAuth(
        status: Int32,
        stdout: String,
        stderr: String
    ) -> Outcome {
        guard status == 0 else {
            let reason = firstLine(stderr)
            return (
                .missing(
                    detail: reason.isEmpty
                        ? String(
                            localized: "Setup.GitHubAuth.SignedOut",
                            defaultValue: "Not signed in to GitHub."
                        )
                        : reason
                ),
                SetupFix(
                    steps: [String(
                        localized: "Setup.GitHubAuth.LoginStep",
                        defaultValue: "Sign in with the GitHub CLI."
                    )],
                    commands: ["gh auth login --scopes repo,workflow"]
                )
            )
        }
        guard let scopes = parseScopes(stdout) else {
            return (
                .warning(
                    detail: String(
                        localized: "Setup.GitHubAuth.UnknownScopes",
                        defaultValue: "Can't read the token's scopes; it needs Contents, Issues, Pull requests, Actions and Workflows write access."
                    )
                ),
                nil
            )
        }
        let absent = requiredScopes.filter { !scopes.contains($0) }
        guard absent.isEmpty else {
            let list = absent.joined(separator: ",")
            return (
                .missing(
                    detail: String(
                        localized: "Setup.GitHubAuth.MissingScopes",
                        defaultValue: "The token lacks these scopes: \(list)"
                    )
                ),
                SetupFix(
                    steps: [String(
                        localized: "Setup.GitHubAuth.RefreshStep",
                        defaultValue: "Add the missing scopes to your login."
                    )],
                    commands: ["gh auth refresh --scopes \(list)"]
                )
            )
        }
        guard let login = parseLogin(stdout) else {
            return (
                .ok(detail: String(
                    localized: "Setup.GitHubAuth.SignedIn",
                    defaultValue: "Signed in"
                )),
                nil
            )
        }
        return (
            .ok(detail: String(
                localized: "Setup.GitHubAuth.SignedInAs",
                defaultValue: "Signed in as \(login)"
            )),
            nil
        )
    }

    public static func supportsBackgroundSessions(help: String) -> Bool {
        help.contains("--bg")
    }

    /// Only `loggedIn` and `authMethod` are read; nothing else is kept.
    public static func claudeAuth(json: String) -> Outcome {
        let login = SetupFix(
            steps: [String(
                localized: "Setup.ClaudeAuth.LoginStep",
                defaultValue: "Sign in to Claude Code."
            )],
            commands: ["claude auth login"]
        )
        let dto: ClaudeAuthDTO
        do {
            dto = try JSONDecoder().decode(
                ClaudeAuthDTO.self,
                from: Data(json.utf8)
            )
        } catch {
            // Never log the payload: it holds account details.
            logger.error("Claude auth status not decodable")
            return (
                .missing(detail: String(
                    localized: "Setup.ClaudeAuth.Unreadable",
                    defaultValue: "Can't read the sign-in status."
                )),
                login
            )
        }
        guard dto.loggedIn else {
            return (
                .missing(detail: String(
                    localized: "Setup.ClaudeAuth.SignedOut",
                    defaultValue: "Not signed in to Claude Code."
                )),
                login
            )
        }
        guard let method = dto.authMethod, method != "claude.ai" else {
            return (
                .ok(detail: String(
                    localized: "Setup.ClaudeAuth.SignedIn",
                    defaultValue: "Signed in (claude.ai)"
                )),
                nil
            )
        }
        return (
            .warning(detail: String(
                localized: "Setup.ClaudeAuth.OtherMethod",
                defaultValue: "Signed in with \(method); agents need a claude.ai login for connectors such as the design canvas."
            )),
            login
        )
    }

    /// True for a full Xcode, false for the Command Line Tools or no path.
    public static func isFullXcode(selectedPath: String) -> Bool {
        let path = selectedPath.trimmingCharacters(in: .whitespacesAndNewlines)
        return !path.isEmpty && !path.hasSuffix("CommandLineTools")
    }

    public static func isSSHSigning(format: String) -> Bool {
        format.trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased() == "ssh"
    }

    public static func isSigningEnabled(config: String) -> Bool {
        config.trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased() == "true"
    }
}
