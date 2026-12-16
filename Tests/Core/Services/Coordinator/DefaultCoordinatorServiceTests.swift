import Foundation
import Testing
@testable import ProjectManager

struct DefaultCoordinatorServiceTests {
    private let repository = Repository(
        id: "o/TabBook",
        owner: "o",
        name: "TabBook",
        isPrivate: false,
        defaultBranch: "main"
    )
    private let paths = AppPaths(root: URL(filePath: "/tmp/pm-test"))

    private func makeService(
        runner: MockProcessRunner
    ) -> DefaultCoordinatorService {
        DefaultCoordinatorService(
            runner: runner,
            locator: MockExecutableLocator(),
            settings: MockSettingsStore(),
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
            "rex new pm-tabbook --json --cwd /tmp/clone -- /usr/bin/claude"
        ))
        #expect(new.contains("--model claude-sonnet-5-5"))
        #expect(new.contains("--session-id "))
        #expect(new.contains("--append-system-prompt "))
        #expect(new.contains("/tmp/pm-test/settings.proposed.json"))
    }

    @Test func openSkipsAnExistingSession() async throws {
        let runner = MockProcessRunner(
            outputs: [
                "rex ls": ProcessOutput(
                    status: 0,
                    stdout: "pm-tabbook  running\n",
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
                "rex send -s pm-tabbook hello",
                "rex send-key -s pm-tabbook enter"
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
