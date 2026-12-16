import Foundation

/// Sample checks for previews.
enum SetupSamples {
    static func ok(
        _ id: SetupCheckID,
        _ title: String,
        required: Bool = true
    ) -> SetupCheck {
        SetupCheck(
            id: id,
            title: title,
            purpose: "Needed by the agents.",
            isRequired: required,
            status: .ok(detail: "Installed")
        )
    }

    static let allReady: [SetupCheck] = [
        ok(.commandLineTools, "Command line tools"),
        ok(.gitHubCLI, "GitHub CLI"),
        ok(.gitHubAuth, "GitHub sign-in"),
        ok(.claudeCode, "Claude Code"),
        ok(.claudeAuth, "Claude sign-in"),
        ok(.jq, "jq"),
        ok(.xcode, "Xcode", required: false),
        ok(.rex, "Rex", required: false),
    ]

    static let freshMac: [SetupCheck] = [
        SetupCheck(
            id: .commandLineTools,
            title: "Command line tools",
            purpose: "Provides git, which every repository operation uses.",
            isRequired: true,
            status: .missing(
                detail: "The command line developer tools are missing."
            ),
            fix: SetupFix(
                steps: ["Install the command line developer tools."],
                commands: ["xcode-select --install"]
            )
        ),
        SetupCheck(
            id: .gitHubCLI,
            title: "GitHub CLI",
            purpose: "Talks to GitHub for issues, pull requests and Actions.",
            isRequired: true,
            status: .missing(detail: "The GitHub CLI isn't installed."),
            fix: SetupFix(
                steps: ["Install the GitHub CLI with Homebrew."],
                commands: ["brew install gh"],
                learnMoreURL: URL(string: "https://cli.github.com")
            )
        ),
        SetupCheck(
            id: .claudeCode,
            title: "Claude Code",
            purpose: "Runs the agents that work on your issues.",
            isRequired: true,
            status: .missing(detail: "Claude Code isn't installed."),
            fix: SetupFix(
                steps: ["Install Claude Code."],
                commands: ["curl -fsSL https://claude.ai/install.sh | bash"],
                learnMoreURL: URL(
                    string: "https://docs.claude.com/en/docs/claude-code/setup"
                )
            )
        ),
        ok(.jq, "jq"),
        SetupCheck(
            id: .xcode,
            title: "Xcode",
            purpose: "Builds and tests Xcode projects.",
            isRequired: false,
            status: .warning(detail: "Building Xcode projects needs Xcode."),
            fix: SetupFix(
                steps: ["Install Xcode from the App Store"],
                commands: ["sudo xcode-select -s /Applications/Xcode.app"]
            )
        ),
        SetupCheck(
            id: .rex,
            title: "Rex",
            purpose: "Lets the app drive the Coordinator session.",
            isRequired: false,
            status: .warning(
                detail: "Without Rex the Coordinator opens in Terminal instead."
            ),
            fix: SetupFix(
                steps: [
                    "Install Rex and open it once to manage the Coordinator "
                        + "from the app."
                ]
            )
        ),
    ]

    static let longStrings: [SetupCheck] = [
        SetupCheck(
            id: .gitHubAuth,
            title: "GitHub sign-in with a remarkably long descriptive title",
            purpose: "Needs repo and workflow access to manage issues, "
                + "pull requests and Actions, and to create workflow files "
                + "in every repository that you add to the app.",
            isRequired: true,
            status: .missing(
                detail: "The token lacks these scopes: repo,workflow,"
                    + "read:org,gist,notifications,admin:public_key"
            ),
            fix: SetupFix(
                steps: [
                    "Add the missing scopes to your login, then come back "
                        + "and check again so the app can continue."
                ],
                commands: [
                    "gh auth refresh --scopes repo,workflow,read:org,gist,"
                        + "notifications,admin:public_key,admin:gpg_key"
                ],
                learnMoreURL: URL(string: "https://cli.github.com/manual")
            )
        ),
    ]
}
