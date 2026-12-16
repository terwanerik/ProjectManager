import Testing
@testable import ProjectManager

struct SetupOutputParserTests {
    nonisolated static let body = "{\"login\":\"erik\"}"

    nonisolated static func response(scopes: String?) -> String {
        let header = scopes.map { "X-OAuth-Scopes: \($0)\r\n" } ?? ""
        return "HTTP/2.0 200 OK\r\n\(header)Server: GitHub\r\n\r\n\(body)"
    }

    @Test func scopesParsedCaseInsensitively() {
        let text = "HTTP/2.0 200 OK\nx-oauth-scopes: repo, workflow\n\n{}"
        #expect(SetupOutputParser.parseScopes(text) == ["repo", "workflow"])
        #expect(SetupOutputParser.parseScopes("HTTP/2.0 200 OK\n\n{}") == nil)
    }

    @Test func loginParsed() {
        let text = Self.response(scopes: "repo")
        #expect(SetupOutputParser.parseLogin(text) == "erik")
        #expect(SetupOutputParser.parseLogin("no body") == nil)
    }

    @Test func allScopesPresentIsOk() {
        let outcome = SetupOutputParser.gitHubAuth(
            status: 0,
            stdout: Self.response(scopes: "repo, workflow, read:org"),
            stderr: ""
        )
        #expect(outcome.status == .ok(detail: "Signed in as erik"))
        #expect(outcome.fix == nil)
    }

    @Test func missingWorkflowRefreshesOnlyThatScope() {
        let outcome = SetupOutputParser.gitHubAuth(
            status: 0,
            stdout: Self.response(scopes: "repo"),
            stderr: ""
        )
        guard case .missing = outcome.status else {
            Issue.record("expected missing")
            return
        }
        #expect(outcome.fix?.commands == ["gh auth refresh --scopes workflow"])
    }

    @Test func absentHeaderWarns() {
        let outcome = SetupOutputParser.gitHubAuth(
            status: 0,
            stdout: Self.response(scopes: nil),
            stderr: ""
        )
        guard case .warning = outcome.status else {
            Issue.record("expected warning")
            return
        }
        #expect(outcome.fix == nil)
    }

    @Test func loggedOutIsMissingWithLogin() {
        let outcome = SetupOutputParser.gitHubAuth(
            status: 1,
            stdout: "",
            stderr: "You are not logged in\nmore"
        )
        #expect(outcome.status == .missing(detail: "You are not logged in"))
        #expect(
            outcome.fix?.commands == ["gh auth login --scopes repo,workflow"]
        )
    }

    @Test func claudeAuthBranches() {
        let ok = SetupOutputParser.claudeAuth(
            json: "{\"loggedIn\":true,\"authMethod\":\"claude.ai\"}"
        )
        #expect(ok.status == .ok(detail: "Signed in (claude.ai)"))
        #expect(ok.fix == nil)

        let other = SetupOutputParser.claudeAuth(
            json: "{\"loggedIn\":true,\"authMethod\":\"api_key\"}"
        )
        guard case .warning(let detail) = other.status else {
            Issue.record("expected warning")
            return
        }
        #expect(detail.contains("api_key"))

        let out = SetupOutputParser.claudeAuth(json: "{\"loggedIn\":false}")
        guard case .missing = out.status else {
            Issue.record("expected missing")
            return
        }
        #expect(out.fix?.commands == ["claude auth login"])

        let bad = SetupOutputParser.claudeAuth(json: "nope")
        guard case .missing = bad.status else {
            Issue.record("expected missing")
            return
        }
    }

    @Test func backgroundDetection() {
        #expect(SetupOutputParser.supportsBackgroundSessions(
            help: "Options:\n  --bg  Run in background"
        ))
        #expect(!SetupOutputParser.supportsBackgroundSessions(
            help: "Options:\n  --print"
        ))
    }

    @Test func xcodePathClassification() {
        #expect(SetupOutputParser.isFullXcode(
            selectedPath: "/Applications/Xcode.app/Contents/Developer\n"
        ))
        #expect(!SetupOutputParser.isFullXcode(
            selectedPath: "/Library/Developer/CommandLineTools\n"
        ))
        #expect(!SetupOutputParser.isFullXcode(selectedPath: ""))
    }

    @Test func signingBranches() {
        #expect(SetupOutputParser.isSigningEnabled(config: "true\n"))
        #expect(!SetupOutputParser.isSigningEnabled(config: "false\n"))
        #expect(SetupOutputParser.isSSHSigning(format: "ssh\n"))
        #expect(!SetupOutputParser.isSSHSigning(format: "openpgp\n"))
    }
}
