import Foundation
import Testing
@testable import ProjectManager

private actor NamedLocator: ExecutableLocator {
    let missing: Set<String>

    init(missing: Set<String> = []) {
        self.missing = missing
    }

    func locate(_ name: String) async throws(ProcessError) -> URL {
        if missing.contains(name) { throw .notFound(name) }
        return URL(filePath: "/usr/bin/\(name)")
    }
}

struct DefaultSetupServiceTests {
    private static let user = "HTTP/2.0 200 OK\r\n"
        + "X-OAuth-Scopes: repo, workflow\r\n\r\n{\"login\":\"erik\"}"

    private static func outputs() -> [String: ProcessOutput] {
        func ok(_ out: String) -> ProcessOutput {
            ProcessOutput(status: 0, stdout: out, stderr: "")
        }
        return [
            "xcode-select -p": ok("/Applications/Xcode.app/Contents/Developer"),
            "gh --version": ok("gh version 2.0.0\nmore"),
            "gh api -i user": ok(user),
            "claude --help": ok("  --bg  background"),
            "claude --version": ok("2.1.0 (Claude Code)"),
            "claude auth status --json": ok(
                "{\"loggedIn\":true,\"authMethod\":\"claude.ai\"}"
            ),
            "xcodebuild -version": ok("Xcode 27.2\nBuild"),
            "git config --global --get commit.gpgsign": ProcessOutput(
                status: 1,
                stdout: "",
                stderr: ""
            )
        ]
    }

    @Test func fullyConfiguredMachineIsAllOk() async {
        let service = DefaultSetupService(
            runner: MockProcessRunner(outputs: Self.outputs()),
            locator: NamedLocator()
        )
        let checks = await service.runChecks()
        #expect(checks.map(\.id) == SetupCheckID.allCases)
        for check in checks where check.id != .commitSigning {
            guard case .ok = check.status else {
                Issue.record("\(check.id) is \(check.status)")
                continue
            }
            #expect(check.fix == nil)
        }
        #expect(
            checks.first { $0.id == .commitSigning }?.status
                == .notApplicable
        )
    }

    @Test func missingGitHubCLIRunsNoGitHubCommands() async {
        let runner = MockProcessRunner(outputs: Self.outputs())
        let service = DefaultSetupService(
            runner: runner,
            locator: NamedLocator(missing: ["gh"])
        )
        let checks = await service.runChecks()
        let auth = checks.first { $0.id == .gitHubAuth }
        #expect(
            auth?.status == .missing(detail: "Install the GitHub CLI first")
        )
        #expect(auth?.fix == nil)
        let cli = checks.first { $0.id == .gitHubCLI }
        #expect(cli?.fix?.commands == ["brew install gh"])
        let calls = await runner.calls
        #expect(!calls.contains { $0.hasPrefix("gh ") })
    }

    private static func sshOutputs(
        program: ProcessOutput,
        keys: ProcessOutput
    ) -> [String: ProcessOutput] {
        var outputs = Self.outputs()
        outputs["git config --global --get commit.gpgsign"] =
            ProcessOutput(status: 0, stdout: "true\n", stderr: "")
        outputs["git config --global --get gpg.format"] =
            ProcessOutput(status: 0, stdout: "ssh\n", stderr: "")
        outputs["git config --global --get gpg.ssh.program"] = program
        outputs["ssh-add -L"] = keys
        return outputs
    }

    private static let noProgram = ProcessOutput(
        status: 1,
        stdout: "",
        stderr: ""
    )

    private static func signing(
        _ checks: [SetupCheck]
    ) -> SetupCheck? {
        checks.first { $0.id == .commitSigning }
    }

    @Test func sshSigningWithLoadedKeyIsOk() async {
        let service = DefaultSetupService(
            runner: MockProcessRunner(outputs: Self.sshOutputs(
                program: Self.noProgram,
                keys: ProcessOutput(
                    status: 0,
                    stdout: "ssh-ed25519 AAAA key\n",
                    stderr: ""
                )
            )),
            locator: NamedLocator()
        )
        let check = Self.signing(await service.runChecks())
        #expect(check?.status == .ok(detail: "SSH signing"))
        #expect(check?.fix == nil)
    }

    @Test func sshSigningWithoutKeyWarnsWithFix() async {
        let service = DefaultSetupService(
            runner: MockProcessRunner(outputs: Self.sshOutputs(
                program: Self.noProgram,
                keys: ProcessOutput(
                    status: 1,
                    stdout: "",
                    stderr: "The agent has no identities."
                )
            )),
            locator: NamedLocator()
        )
        let check = Self.signing(await service.runChecks())
        guard case .warning = check?.status else {
            Issue.record("Expected a warning, got \(String(describing: check))")
            return
        }
        #expect(
            check?.fix?.commands
                == ["ssh-add --apple-use-keychain ~/.ssh/id_ed25519"]
        )
    }

    @Test func sshSigningWithCustomProgramSkipsSSHAdd() async {
        let runner = MockProcessRunner(outputs: Self.sshOutputs(
            program: ProcessOutput(
                status: 0,
                stdout: "/Applications/1Password.app/Contents/MacOS/"
                    + "op-ssh-sign\n",
                stderr: ""
            ),
            keys: Self.noProgram
        ))
        let service = DefaultSetupService(
            runner: runner,
            locator: NamedLocator()
        )
        let check = Self.signing(await service.runChecks())
        #expect(check?.status == .ok(detail: "SSH signing"))
        let calls = await runner.calls
        #expect(!calls.contains { $0.hasPrefix("ssh-add") })
    }

    @Test func sshSigningWithoutSSHAddWarns() async {
        let service = DefaultSetupService(
            runner: MockProcessRunner(outputs: Self.sshOutputs(
                program: Self.noProgram,
                keys: Self.noProgram
            )),
            locator: NamedLocator(missing: ["ssh-add"])
        )
        let check = Self.signing(await service.runChecks())
        guard case .warning = check?.status else {
            Issue.record("Expected a warning, got \(String(describing: check))")
            return
        }
    }
}
