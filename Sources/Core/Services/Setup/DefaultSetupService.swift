import Foundation
import OSLog

public actor DefaultSetupService: SetupService {
    private let runner: any ProcessRunner
    private let locator: any ExecutableLocator
    private let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "App",
        category: "SetupService"
    )

    private static let xcodeSelect = URL(filePath: "/usr/bin/xcode-select")
    private static let xcodebuild = URL(filePath: "/usr/bin/xcodebuild")

    public init(
        runner: any ProcessRunner = DefaultProcessRunner(),
        locator: any ExecutableLocator
    ) {
        self.runner = runner
        self.locator = locator
    }

    public func runChecks() async -> [SetupCheck] {
        var checks: [SetupCheck] = []
        for id in SetupCheckID.allCases {
            checks.append(await check(id))
        }
        return checks
    }

    private func check(_ id: SetupCheckID) async -> SetupCheck {
        switch id {
        case .commandLineTools: await commandLineTools()
        case .gitHubCLI: await gitHubCLI()
        case .gitHubAuth: await gitHubAuth()
        case .claudeCode: await claudeCode()
        case .claudeAuth: await claudeAuth()
        case .xcode: await xcode()
        case .commitSigning: await commitSigning()
        case .rex: await rex()
        }
    }

    // MARK: Process helpers

    private func locate(_ name: String) async -> URL? {
        do {
            return try await locator.locate(name)
        } catch {
            logger.debug("\(name, privacy: .public) not found")
            return nil
        }
    }

    /// A failed launch reports as status -1 with the reason in stderr.
    private func exec(
        _ url: URL,
        _ arguments: [String]
    ) async -> ProcessOutput {
        do {
            return try await runner.run(
                url,
                arguments: arguments,
                directory: nil,
                environment: nil,
                stdin: nil
            )
        } catch {
            let name = url.lastPathComponent
            let message = error.localizedDescription
            logger.error("\(name, privacy: .public) failed: \(message)")
            return ProcessOutput(
                status: -1,
                stdout: "",
                stderr: error.localizedDescription
            )
        }
    }

    private func failure(_ output: ProcessOutput, fallback: String) -> String {
        let line = SetupOutputParser.firstLine(output.stderr)
        return line.isEmpty ? fallback : line
    }

    // MARK: Checks

    private func commandLineTools() async -> SetupCheck {
        let output = await exec(Self.xcodeSelect, ["-p"])
        let git = await locate("git")
        let status: SetupStatus
        var fix: SetupFix?
        if output.status == 0, git != nil {
            status = .ok(detail: SetupOutputParser.firstLine(output.stdout))
        } else {
            status = .missing(detail: failure(
                output,
                fallback: String(
                    localized: "Setup.CommandLineTools.Missing",
                    defaultValue: "The command line developer tools are missing."
                )
            ))
            fix = SetupFix(
                steps: [String(
                    localized: "Setup.CommandLineTools.Step",
                    defaultValue: "Install the command line developer tools."
                )],
                commands: ["xcode-select --install"]
            )
        }
        return SetupCheck(
            id: .commandLineTools,
            title: String(
                localized: "Setup.CommandLineTools.Title",
                defaultValue: "Command line tools"
            ),
            purpose: String(
                localized: "Setup.CommandLineTools.Purpose",
                defaultValue: "Provides git, which every repository operation uses."
            ),
            isRequired: true,
            status: status,
            fix: fix
        )
    }

    private func gitHubCLI() async -> SetupCheck {
        var status: SetupStatus
        var fix: SetupFix?
        if let gh = await locate("gh") {
            let output = await exec(gh, ["--version"])
            status = output.status == 0
                ? .ok(detail: SetupOutputParser.firstLine(output.stdout))
                : .missing(detail: failure(
                    output,
                    fallback: String(
                        localized: "Setup.GitHubCLI.Broken",
                        defaultValue: "The GitHub CLI doesn't run."
                    )
                ))
        } else {
            status = .missing(detail: String(
                localized: "Setup.GitHubCLI.Missing",
                defaultValue: "The GitHub CLI isn't installed."
            ))
            fix = SetupFix(
                steps: [String(
                    localized: "Setup.GitHubCLI.Step",
                    defaultValue: "Install the GitHub CLI with Homebrew."
                )],
                commands: ["brew install gh"],
                learnMoreURL: URL(string: "https://cli.github.com")
            )
        }
        return SetupCheck(
            id: .gitHubCLI,
            title: String(
                localized: "Setup.GitHubCLI.Title",
                defaultValue: "GitHub CLI"
            ),
            purpose: String(
                localized: "Setup.GitHubCLI.Purpose",
                defaultValue: "Talks to GitHub for issues and pull requests."
            ),
            isRequired: true,
            status: status,
            fix: fix
        )
    }

    private func gitHubAuth() async -> SetupCheck {
        let outcome: SetupOutputParser.Outcome
        if let gh = await locate("gh") {
            let output = await exec(gh, ["api", "-i", "user"])
            outcome = SetupOutputParser.gitHubAuth(
                status: output.status,
                stdout: output.stdout,
                stderr: output.stderr
            )
        } else {
            outcome = (
                .missing(detail: String(
                    localized: "Setup.GitHubAuth.InstallFirst",
                    defaultValue: "Install the GitHub CLI first"
                )),
                nil
            )
        }
        return SetupCheck(
            id: .gitHubAuth,
            title: String(
                localized: "Setup.GitHubAuth.Title",
                defaultValue: "GitHub sign-in"
            ),
            purpose: String(
                localized: "Setup.GitHubAuth.Purpose",
                defaultValue: "Needs repo access to manage issues and pull requests."
            ),
            isRequired: true,
            status: outcome.status,
            fix: outcome.fix
        )
    }

    private func claudeCode() async -> SetupCheck {
        var status: SetupStatus
        var fix: SetupFix?
        if let claude = await locate("claude") {
            let help = await exec(claude, ["--help"])
            if SetupOutputParser.supportsBackgroundSessions(help: help.stdout) {
                let version = await exec(claude, ["--version"])
                let line = SetupOutputParser.firstLine(version.stdout)
                status = .ok(detail: line.isEmpty
                    ? String(
                        localized: "Setup.ClaudeCode.Installed",
                        defaultValue: "Installed"
                    )
                    : line
                )
            } else {
                status = .missing(detail: String(
                    localized: "Setup.ClaudeCode.TooOld",
                    defaultValue: "This version can't run background sessions"
                ))
                fix = SetupFix(
                    steps: [String(
                        localized: "Setup.ClaudeCode.UpdateStep",
                        defaultValue: "Update Claude Code."
                    )],
                    commands: ["claude update"]
                )
            }
        } else {
            status = .missing(detail: String(
                localized: "Setup.ClaudeCode.Missing",
                defaultValue: "Claude Code isn't installed."
            ))
            fix = SetupFix(
                steps: [String(
                    localized: "Setup.ClaudeCode.InstallStep",
                    defaultValue: "Install Claude Code."
                )],
                commands: ["curl -fsSL https://claude.ai/install.sh | bash"],
                learnMoreURL: URL(
                    string: "https://docs.claude.com/en/docs/claude-code/setup"
                )
            )
        }
        return SetupCheck(
            id: .claudeCode,
            title: String(
                localized: "Setup.ClaudeCode.Title",
                defaultValue: "Claude Code"
            ),
            purpose: String(
                localized: "Setup.ClaudeCode.Purpose",
                defaultValue: "Runs the agents that work on your issues."
            ),
            isRequired: true,
            status: status,
            fix: fix
        )
    }

    private func claudeAuth() async -> SetupCheck {
        let outcome: SetupOutputParser.Outcome
        if let claude = await locate("claude") {
            let output = await exec(claude, ["auth", "status", "--json"])
            outcome = SetupOutputParser.claudeAuth(json: output.stdout)
        } else {
            outcome = (
                .missing(detail: String(
                    localized: "Setup.ClaudeAuth.InstallFirst",
                    defaultValue: "Install Claude Code first"
                )),
                nil
            )
        }
        return SetupCheck(
            id: .claudeAuth,
            title: String(
                localized: "Setup.ClaudeAuth.Title",
                defaultValue: "Claude sign-in"
            ),
            purpose: String(
                localized: "Setup.ClaudeAuth.Purpose",
                defaultValue: "Agents need a signed-in Claude account."
            ),
            isRequired: true,
            status: outcome.status,
            fix: outcome.fix
        )
    }

    private func xcode() async -> SetupCheck {
        let path = await exec(Self.xcodeSelect, ["-p"])
        let version = await exec(Self.xcodebuild, ["-version"])
        let isFull = path.status == 0
            && SetupOutputParser.isFullXcode(selectedPath: path.stdout)
            && version.status == 0
        return SetupCheck(
            id: .xcode,
            title: String(
                localized: "Setup.Xcode.Title",
                defaultValue: "Xcode"
            ),
            purpose: String(
                localized: "Setup.Xcode.Purpose",
                defaultValue: "Builds and tests Xcode projects."
            ),
            isRequired: false,
            status: isFull
                ? .ok(detail: SetupOutputParser.firstLine(version.stdout))
                : .warning(detail: String(
                    localized: "Setup.Xcode.Missing",
                    defaultValue: "Building Xcode projects needs Xcode."
                )),
            fix: isFull ? nil : SetupFix(
                steps: [String(
                    localized: "Setup.Xcode.Step",
                    defaultValue: "Install Xcode from the App Store"
                )],
                commands: ["sudo xcode-select -s /Applications/Xcode.app"]
            )
        )
    }

    private func commitSigning() async -> SetupCheck {
        var status: SetupStatus = .notApplicable
        var fix: SetupFix?
        if let git = await locate("git") {
            let enabled = await exec(
                git,
                ["config", "--global", "--get", "commit.gpgsign"]
            )
            if enabled.status == 0,
               SetupOutputParser.isSigningEnabled(config: enabled.stdout) {
                let format = await exec(
                    git,
                    ["config", "--global", "--get", "gpg.format"]
                )
                if SetupOutputParser.isSSHSigning(format: format.stdout) {
                    (status, fix) = await sshStatus(git: git)
                } else {
                    (status, fix) = await gpgStatus()
                }
            }
        }
        return SetupCheck(
            id: .commitSigning,
            title: String(
                localized: "Setup.CommitSigning.Title",
                defaultValue: "Commit signing"
            ),
            purpose: String(
                localized: "Setup.CommitSigning.Purpose",
                defaultValue: "Agents commit for you, so signing must work unattended."
            ),
            isRequired: false,
            status: status,
            fix: fix
        )
    }

    private func sshStatus(
        git: URL
    ) async -> (SetupStatus, SetupFix?) {
        let ok = SetupStatus.ok(detail: String(
            localized: "Setup.CommitSigning.SSHOk",
            defaultValue: "SSH signing"
        ))
        // A custom signer (1Password) talks to its own agent.
        let program = await exec(
            git,
            ["config", "--global", "--get", "gpg.ssh.program"]
        )
        if program.status == 0,
           !program.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
            .isEmpty {
            return (ok, nil)
        }
        if let sshAdd = await locate("ssh-add") {
            let keys = await exec(sshAdd, ["-L"])
            if keys.status == 0,
               !keys.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
                .isEmpty {
                return (ok, nil)
            }
        }
        return (
            .warning(detail: String(
                localized: "Setup.CommitSigning.SSHNoKey",
                defaultValue: "Commit signing uses SSH, but the SSH agent has no key loaded, so agents can't sign."
            )),
            SetupFix(
                steps: [String(
                    localized: "Setup.CommitSigning.SSHStep",
                    defaultValue: "Add your signing key to the SSH agent and keychain."
                )],
                commands: ["ssh-add --apple-use-keychain ~/.ssh/id_ed25519"]
            )
        )
    }

    private func gpgStatus() async -> (SetupStatus, SetupFix?) {
        if let gpgconf = await locate("gpgconf") {
            let socket = await exec(
                gpgconf,
                ["--list-dirs", "agent-socket"]
            )
            if socket.status == 0 {
                return (
                    .ok(detail: String(
                        localized: "Setup.CommitSigning.GPG",
                        defaultValue: "GPG signing"
                    )),
                    nil
                )
            }
        }
        return (
            .missing(detail: String(
                localized: "Setup.CommitSigning.GPGMissing",
                defaultValue: "Commit signing is on, but GPG isn't available."
            )),
            SetupFix(
                steps: [String(
                    localized: "Setup.CommitSigning.GPGStep",
                    defaultValue: "Install GPG with Homebrew."
                )],
                commands: ["brew install gnupg"]
            )
        )
    }

    private func rex() async -> SetupCheck {
        let found = await locate("rex") != nil
        return SetupCheck(
            id: .rex,
            title: String(
                localized: "Setup.Rex.Title",
                defaultValue: "Rex"
            ),
            purpose: String(
                localized: "Setup.Rex.Purpose",
                defaultValue: "Lets the app drive the Coordinator session."
            ),
            isRequired: false,
            status: found
                ? .ok(detail: String(
                    localized: "Setup.Rex.Installed",
                    defaultValue: "Installed"
                ))
                : .warning(detail: String(
                    localized: "Setup.Rex.Missing",
                    defaultValue: "Without Rex the Coordinator opens in Terminal instead."
                )),
            fix: found ? nil : SetupFix(
                steps: [String(
                    localized: "Setup.Rex.Step",
                    defaultValue: "Install Rex and open it once to manage the Coordinator from the app."
                )]
            )
        )
    }
}
