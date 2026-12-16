import Foundation
import Testing
@testable import ProjectManager

@MainActor
struct DefaultAgentRunnerTests {
    private func request(
        issue: Int? = 7,
        in folder: URL,
        resume: Bool = false,
        timeLimit: Duration = .seconds(60)
    ) -> AgentRunRequest {
        AgentRunRequest(
            run: AgentRun(
                id: UUID(),
                repositoryID: "o/n",
                issueNumber: issue,
                role: .code,
                model: .opus,
                state: .queued,
                sessionID: UUID(),
                attempt: 1,
                startedAt: Date(timeIntervalSince1970: 0),
                summary: ""
            ),
            prompt: "Do the thing",
            worktree: folder.appending(path: "wt"),
            settingsFile: folder.appending(path: "settings.json"),
            resume: resume,
            timeLimit: timeLimit
        )
    }

    private func tempFolder() -> URL {
        FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
    }

    private func runner(
        _ process: any ProcessRunner,
        folder: URL,
        locator: any ExecutableLocator = MockExecutableLocator(),
        buildScript: URL? = nil,
        tokens: (any TokenProvider)? = nil,
        logs: any LogStore = MockLogStore(),
        startGrace: Duration = .seconds(60)
    ) -> DefaultAgentRunner {
        DefaultAgentRunner(
            runner: process,
            locator: locator,
            guardScript: folder.appending(path: "agent-path-guard.sh"),
            buildScript: buildScript,
            paths: AppPaths(root: folder),
            tokens: tokens,
            logs: logs,
            pollInterval: .milliseconds(10),
            startGrace: startGrace
        )
    }

    private nonisolated static let agentsKey = "claude agents --json --all"

    private func agentsJSON(
        _ request: AgentRunRequest,
        state: String?
    ) -> String {
        let value = state.map { "\"\($0)\"" } ?? "null"
        return """
        [{"id":"ab12cd34","sessionId":
        "\(request.run.sessionID.uuidString.lowercased())",
        "state":\(value)}]
        """
    }

    private func output(_ stdout: String) -> ProcessOutput {
        ProcessOutput(status: 0, stdout: stdout, stderr: "")
    }

    private func finish(
        _ runner: DefaultAgentRunner,
        _ request: AgentRunRequest
    ) async -> [AgentEvent] {
        var events: [AgentEvent] = []
        for await event in await runner.start(request) { events.append(event) }
        return events
    }

    @Test func argumentsForANewRun() {
        let request = request(in: URL(filePath: "/tmp/x"))
        let sessionID = request.run.sessionID.uuidString.lowercased()
        #expect(DefaultAgentRunner.arguments(for: request) == [
            "--bg", "Do the thing",
            "--model", "claude-opus-5-5",
            "--settings", "/tmp/x/settings.json",
            "--session-id", sessionID,
            "--permission-mode", "dontAsk",
            "--name", "o/n#7 \(request.run.role.name)"
        ])
    }

    @Test func resumeUsesResumeFlag() {
        let request = request(in: URL(filePath: "/tmp/x"), resume: true)
        let arguments = DefaultAgentRunner.arguments(for: request)
        #expect(arguments.contains("--resume"))
        #expect(!arguments.contains("--session-id"))
    }

    @Test func nameWithoutAnIssueHasNoNumber() {
        let request = request(issue: nil, in: URL(filePath: "/tmp/x"))
        let arguments = DefaultAgentRunner.arguments(for: request)
        #expect(arguments.last == "o/n \(request.run.role.name)")
    }

    @Test func environmentWithATokenSetsPathAndGHToken() {
        let environment = DefaultAgentRunner.environment(
            token: "abc",
            home: "/Users/x",
            buildScript: nil
        )
        let path = environment["PATH"] ?? ""
        #expect(path.hasPrefix("/Users/x/.local/bin"))
        #expect(path.contains("/opt/homebrew/bin"))
        #expect(environment["GH_TOKEN"] == "abc")
    }

    @Test func environmentNamesTheBuildScript() {
        let environment = DefaultAgentRunner.environment(
            token: nil,
            home: "/Users/x",
            buildScript: "/b/agent-xcodebuild.sh"
        )
        #expect(environment["PM_XCODEBUILD"] == "/b/agent-xcodebuild.sh")
    }

    @Test func startCopiesTheBuildScriptIntoTheBinFolder() async throws {
        let folder = tempFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(
            at: folder,
            withIntermediateDirectories: true
        )
        let source = folder.appending(path: "source.sh")
        try "#!/bin/zsh\n".write(to: source, atomically: true, encoding: .utf8)
        let first = request(in: folder)
        let process = MockProcessRunner()
        await process.setSequence(
            [output(agentsJSON(first, state: "done"))],
            for: Self.agentsKey
        )
        let runner = runner(process, folder: folder, buildScript: source)
        _ = await finish(runner, first)
        let copy = folder.appending(path: "bin/agent-xcodebuild.sh")
        let attributes = try FileManager.default.attributesOfItem(
            atPath: copy.path
        )
        #expect(attributes[.posixPermissions] as? Int == 0o755)
        let settings = try String(
            contentsOf: first.settingsFile,
            encoding: .utf8
        )
        #expect(settings.contains("excludedCommands"))
        #expect(settings.contains(copy.path))
    }

    @Test func environmentWithoutATokenHasNoGHToken() {
        let environment = DefaultAgentRunner.environment(
            token: nil,
            home: "/Users/x",
            buildScript: nil
        )
        #expect(environment["PATH"] != nil)
        #expect(environment["GH_TOKEN"] == nil)
    }

    @Test func sessionStateFindsTheSessionAndMapsStates() {
        let id = UUID()
        let lower = id.uuidString.lowercased()
        func json(_ state: String) -> String {
            #"[{"id":"zzzzzzzz","sessionId":"other","state":"done"},"#
                + #"{"id":"ab12cd34","sessionId":"\#(lower)","#
                + #""state":\#(state)}]"#
        }
        let done = DefaultAgentRunner.sessionState(
            in: json(#""done""#),
            sessionID: id
        )
        #expect(done == BackgroundSession(id: "ab12cd34", state: .done))
        #expect(
            DefaultAgentRunner.sessionState(
                in: json(#""blocked""#),
                sessionID: id
            )?.state == .waiting
        )
        #expect(
            DefaultAgentRunner.sessionState(
                in: json(#""stopped""#),
                sessionID: id
            )?.state == .stopped
        )
        #expect(
            DefaultAgentRunner.sessionState(in: json("null"), sessionID: id)?
                .state == .running
        )
        #expect(
            DefaultAgentRunner.sessionState(in: "[]", sessionID: id) == nil
        )
        #expect(
            DefaultAgentRunner.sessionState(in: "nope", sessionID: id) == nil
        )
    }

    @Test func sessionStateSkipsInteractiveSessionsWithoutID() {
        let id = UUID()
        let lower = id.uuidString.lowercased()
        let json = #"[{"kind":"interactive","name":"x","pid":1,"#
            + #""sessionId":"5c31","startedAt":1,"status":"idle","#
            + #""cwd":"/a","state":null},"#
            + #"{"id":"ab12cd34","sessionId":"\#(lower)","state":"done"}]"#
        #expect(
            DefaultAgentRunner.sessionState(in: json, sessionID: id)
                == BackgroundSession(id: "ab12cd34", state: .done)
        )
    }

    @Test func startPassesTheTokenToTheLaunch() async {
        let folder = tempFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let request = request(in: folder)
        let process = MockProcessRunner()
        await process.setOutput(
            output(agentsJSON(request, state: "done")),
            for: Self.agentsKey
        )
        let runner = runner(
            process,
            folder: folder,
            tokens: MockTokenProvider(token: "secret")
        )
        _ = await finish(runner, request)
        let environments = await process.runEnvironments.compactMap { $0 }
        #expect(!environments.isEmpty)
        #expect(environments.allSatisfy { $0["GH_TOKEN"] == "secret" })
    }

    @Test func streamsLogsAndFinishesWhenDone() async {
        let folder = tempFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let request = request(in: folder)
        let process = MockProcessRunner()
        await process.setOutput(
            output(agentsJSON(request, state: "done")),
            for: Self.agentsKey
        )
        let entries = [
            LogEntry(id: 0, date: nil, kind: .user, text: "Do"),
            LogEntry(id: 1, date: nil, kind: .assistant, text: "Hi"),
            LogEntry(id: 2, date: nil, kind: .assistant, text: "Done")
        ]
        let runner = runner(
            process,
            folder: folder,
            logs: MockLogStore(logs: [request.run.sessionID: entries])
        )
        let events = await finish(runner, request)
        #expect(events.first == .started(sessionID: request.run.sessionID))
        let logs = events.compactMap { event -> LogEntry? in
            if case .log(let entry) = event { entry } else { nil }
        }
        #expect(logs == entries)
        guard case .finished(let outcome) = events.last else {
            Testing.Issue.record("No finished event")
            return
        }
        #expect(outcome.exitCode == 0)
        #expect(outcome.resultText == "Done")
        #expect(outcome.costUSD == nil)
        #expect(!outcome.timedOut)
        #expect(
            FileManager.default.fileExists(atPath: request.settingsFile.path)
        )
    }

    @Test func waitingStopsTheSessionAndFails() async {
        let folder = tempFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let request = request(in: folder)
        let process = MockProcessRunner()
        await process.setOutput(
            output(agentsJSON(request, state: "blocked")),
            for: Self.agentsKey
        )
        let runner = runner(process, folder: folder)
        let events = await finish(runner, request)
        guard case .finished(let outcome) = events.last else {
            Testing.Issue.record("No finished event")
            return
        }
        #expect(outcome.exitCode == 1)
        #expect(await process.calls.contains("claude stop ab12cd34"))
    }

    @Test func stoppedSessionExitsWithOne() async {
        let folder = tempFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let request = request(in: folder)
        let process = MockProcessRunner()
        await process.setOutput(
            output(agentsJSON(request, state: "stopped")),
            for: Self.agentsKey
        )
        let events = await finish(runner(process, folder: folder), request)
        guard case .finished(let outcome) = events.last else {
            Testing.Issue.record("No finished event")
            return
        }
        #expect(outcome.exitCode == 1)
        #expect(!outcome.timedOut)
    }

    @Test func runningThenDoneKeepsPolling() async {
        let folder = tempFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let request = request(in: folder)
        let process = MockProcessRunner()
        await process.setSequence([
            output(agentsJSON(request, state: nil)),
            output(agentsJSON(request, state: nil)),
            output(agentsJSON(request, state: "done"))
        ], for: Self.agentsKey)
        let events = await finish(runner(process, folder: folder), request)
        guard case .finished(let outcome) = events.last else {
            Testing.Issue.record("No finished event")
            return
        }
        #expect(outcome.exitCode == 0)
        let polls = await process.calls.filter { $0 == Self.agentsKey }
        #expect(polls.count == 3)
    }

    @Test func timeLimitStopsTheSessionAndFlagsTimeout() async {
        let folder = tempFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let request = request(in: folder, timeLimit: .milliseconds(30))
        let process = MockProcessRunner()
        // Running well past the 30 ms limit, so the watchdog fires first.
        let running = output(agentsJSON(request, state: nil))
        await process.setSequence(
            Array(repeating: running, count: 30)
                + [output(agentsJSON(request, state: "stopped"))],
            for: Self.agentsKey
        )
        let events = await finish(runner(process, folder: folder), request)
        guard case .finished(let outcome) = events.last else {
            Testing.Issue.record("No finished event")
            return
        }
        #expect(outcome.timedOut)
        #expect(outcome.exitCode == 1)
        #expect(await process.calls.contains("claude stop ab12cd34"))
    }

    @Test func launchFailureFinishesWithTheError() async {
        let folder = tempFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let request = request(in: folder)
        let process = MockProcessRunner()
        let launchKey = (
            ["claude"] + DefaultAgentRunner.arguments(for: request)
        ).joined(separator: " ")
        await process.setOutput(
            ProcessOutput(status: 1, stdout: "", stderr: "boom"),
            for: launchKey
        )
        let events = await finish(runner(process, folder: folder), request)
        guard case .finished(let outcome) = events.last else {
            Testing.Issue.record("No finished event")
            return
        }
        #expect(outcome.exitCode == -1)
        #expect(outcome.resultText.contains("boom"))
        let calls = await process.calls
        #expect(!calls.contains(Self.agentsKey))
    }

    @Test func aSessionThatNeverAppearsFails() async {
        let folder = tempFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let process = MockProcessRunner(
            outputs: [Self.agentsKey: output("[]")]
        )
        let runner = runner(
            process,
            folder: folder,
            startGrace: .milliseconds(50)
        )
        let events = await finish(runner, request(in: folder))
        guard case .finished(let outcome) = events.last else {
            Testing.Issue.record("No finished event")
            return
        }
        #expect(outcome.exitCode == -1)
        #expect(outcome.resultText.contains("session not found"))
    }

    @Test func missingClaudeFailsTheRun() async {
        let folder = tempFolder()
        let runner = runner(
            MockProcessRunner(),
            folder: folder,
            locator: MockExecutableLocator(error: .notFound("claude"))
        )
        let events = await finish(runner, request(in: folder))
        guard case .finished(let outcome) = events.last else {
            Testing.Issue.record("No finished event")
            return
        }
        #expect(outcome.exitCode == -1)
        let expected = AgentError.claudeNotFound.localizedDescription
        #expect(outcome.resultText == expected)
    }

    @Test func refusesASecondRunForTheSameIssue() async {
        let folder = tempFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let first = request(in: folder)
        let process = MockProcessRunner()
        let running = output(agentsJSON(first, state: nil))
        await process.setSequence([running], for: Self.agentsKey)
        let runner = runner(process, folder: folder, startGrace: .seconds(5))
        // Dropping a stream cancels its run, so keep it alive.
        let firstStream = await runner.start(first)
        let events = await finish(runner, request(in: folder))
        guard case .finished(let outcome) = events.last else {
            Testing.Issue.record("No finished event")
            return
        }
        #expect(outcome.exitCode == -1)
        let expected = AgentError.alreadyRunning.localizedDescription
        #expect(outcome.resultText == expected)
        await process.setSequence(
            [output(agentsJSON(first, state: "stopped"))],
            for: Self.agentsKey
        )
        await runner.stop(runID: first.run.id)
        for await _ in firstStream {}
    }
}
