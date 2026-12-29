import Foundation
import Testing
@testable import ProjectManager

struct DefaultCoordinatorServiceTests {
    private let repository = Repository(
        id: "o/Fieldnote",
        owner: "o",
        name: "Fieldnote",
        isPrivate: false,
        defaultBranch: "main"
    )
    private let paths = AppPaths(root: URL(filePath: "/tmp/pm-test"))

    private func makeService(
        runner: MockProcessRunner,
        settings: AppSettings = .defaults
    ) -> DefaultCoordinatorService {
        DefaultCoordinatorService(
            runner: runner,
            locator: MockExecutableLocator(),
            settings: MockSettingsStore(settings: settings),
            paths: paths,
            claudeProjects: URL(filePath: "/tmp/pm-test-claude")
        )
    }

    @Test func availableWhenRexListsSessions() async {
        let runner = MockProcessRunner()
        #expect(await makeService(runner: runner).isAvailable())
        #expect(await runner.calls == ["rex ls"])
    }

    @Test func unavailableWhenRexFails() async {
        let runner = MockProcessRunner(
            defaultOutput: ProcessOutput(status: 1, stdout: "", stderr: "")
        )
        #expect(await makeService(runner: runner).isAvailable() == false)
    }

    @Test func openCreatesSessionWithClaudeArguments() async throws {
        let runner = MockProcessRunner()
        let clone = URL(filePath: "/tmp/clone")
        try await makeService(runner: runner).open(
            for: repository,
            clone: clone
        )
        let calls = await runner.calls
        #expect(calls.count == 2)
        let new = try #require(calls.last)
        #expect(new.hasPrefix(
            "rex new pm-fieldnote --json --cwd /tmp/clone -- /usr/bin/claude"
        ))
        #expect(new.contains("--model opus --effort medium "))
        #expect(new.contains("--session-id "))
        #expect(new.contains("--append-system-prompt "))
        #expect(new.contains("/tmp/pm-test/settings.proposed.json"))
    }

    @Test func openPassesAPinnedCoordinatorModel() async throws {
        let runner = MockProcessRunner()
        var settings = AppSettings.defaults
        settings.repositories = [
            RepositorySettings(
                repositoryID: repository.id,
                models: [.coordinator: .opus5_6],
                efforts: [.coordinator: .high]
            )
        ]
        try await makeService(runner: runner, settings: settings).open(
            for: repository,
            clone: URL(filePath: "/tmp/clone")
        )
        let new = try #require(await runner.calls.last)
        #expect(new.contains("--model claude-opus-5-6 --effort high "))
    }

    @Test func terminalScriptStartsThenResumesSession() async throws {
        let root = FileManager.default.temporaryDirectory
            .appending(path: "pm-\(UUID().uuidString)")
        defer {
            do {
                try FileManager.default.removeItem(at: root)
            } catch {}
        }
        let service = DefaultCoordinatorService(
            runner: MockProcessRunner(),
            locator: MockExecutableLocator(),
            settings: MockSettingsStore(),
            paths: AppPaths(root: root),
            claudeProjects: root.appending(path: "claude")
        )
        let clone = URL(filePath: "/tmp/my clone")
        let url = try await service.openInTerminal(
            for: repository,
            clone: clone
        )
        #expect(url == root.appending(path: "coordinator/o-Fieldnote.command"))
        let mode = try FileManager.default.attributesOfItem(
            atPath: url.path
        )[.posixPermissions] as? Int
        #expect(mode == 0o755)
        let first = try String(contentsOf: url, encoding: .utf8)
        #expect(first.hasPrefix("#!/bin/zsh\ncd '/tmp/my clone'\nexec "))
        #expect(first.contains("'/usr/bin/claude' '--model'"))
        #expect(first.contains("'--session-id' '"))
        let id = try #require(
            first.components(separatedBy: "'--session-id' '").last?
                .prefix(36)
        )
        #expect(String(id) == id.lowercased())
        _ = try await service.openInTerminal(for: repository, clone: clone)
        let second = try String(contentsOf: url, encoding: .utf8)
        #expect(second.contains("'--resume' '\(id)'"))
        #expect(!second.contains("--session-id"))
    }

    @Test func openSkipsAnExistingSession() async throws {
        let runner = MockProcessRunner(
            outputs: [
                "rex ls": ProcessOutput(
                    status: 0,
                    stdout: "pm-fieldnote  running\n",
                    stderr: ""
                )
            ]
        )
        try await makeService(runner: runner).open(
            for: repository,
            clone: URL(filePath: "/tmp/clone")
        )
        #expect(await runner.calls == ["rex ls"])
    }

    @Test func sendTypesTextThenPressesEnter() async throws {
        let runner = MockProcessRunner()
        try await makeService(runner: runner).send("hello", to: repository)
        #expect(
            await runner.calls == [
                "rex send -s pm-fieldnote hello",
                "rex send-key -s pm-fieldnote enter"
            ]
        )
    }

    @Test func sendFailureThrows() async {
        let runner = MockProcessRunner(
            defaultOutput: ProcessOutput(status: 1, stdout: "", stderr: "no")
        )
        await #expect(throws: CoordinatorError.sendFailed("no")) {
            try await makeService(runner: runner)
                .send("hello", to: repository)
        }
    }
}
