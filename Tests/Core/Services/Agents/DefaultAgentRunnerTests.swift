import Foundation
import Testing
@testable import ProjectManager

@MainActor
struct DefaultAgentRunnerTests {
    private func request(
        issue: Int? = 7,
        in folder: URL,
        resume: Bool = false,
        model: ModelChoice = .opus,
        effort: EffortLevel? = nil,
        timeLimit: Duration = .seconds(60)
    ) -> AgentRunRequest {
        AgentRunRequest(
            run: AgentRun(
                id: UUID(),
                repositoryID: "o/n",
                issueNumber: issue,
                role: .code,
                model: model,
                state: .queued,
                sessionID: UUID(),
                attempt: 1,
                startedAt: Date(timeIntervalSince1970: 0),
                summary: "",
                effort: effort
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
        tokens: (any TokenProvider)? = nil,
        logs: any LogStore = MockLogStore(),
        startGrace: Duration = .seconds(60)
    ) -> DefaultAgentRunner {
        DefaultAgentRunner(
            runner: process,
            locator: locator,
            paths: AppPaths(root: folder),
            tokens: tokens,
            logs: logs,
            pollInterval: .milliseconds(10),
            startGrace: startGrace
        )
    }

    private nonisolated static let agentsKey = "claude agents --json --all"
    private nonisolated static let launchStdout = """
    backgrounded · ab12cd34 · pm-bgtest
      claude agents             list sessions
      claude attach ab12cd34    open in this terminal
      claude logs ab12cd34      show recent output
      claude stop ab12cd34      stop this session
    """
    /// The UUID `claude --bg` picked, which is not the one in the request.
    private nonisolated static let realSessionID = UUID()

    private func launchKey(_ request: AgentRunRequest) -> String {
        (["claude"] + DefaultAgentRunner.arguments(for: request))
            .joined(separator: " ")
    }

    private func process(for request: AgentRunRequest) -> MockProcessRunner {
        MockProcessRunner(
            outputs: [
                launchKey(request): ProcessOutput(
                    status: 0,
                    stdout: Self.launchStdout,
                    stderr: "warning: --bg manages the session id"
                )
            ]
        )
    }

    private func agentsJSON(
        _ request: AgentRunRequest,
        state: String?,
        status: String? = nil
    ) -> String {
        let value = state.map { "\"\($0)\"" } ?? "null"
        let extra = status.map { ",\"status\":\"\($0)\"" } ?? ""
        return """
        [{"id":"ab12cd34","sessionId":
        "\(Self.realSessionID.uuidString.lowercased())",
        "state":\(value)\(extra)}]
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
        #expect(DefaultAgentRunner.arguments(for: request) == [
            "--bg", "Do the thing",
            "--model", "opus",
            "--settings", "/tmp/x/settings.json",
            "--setting-sources", "project,local",
            "--permission-mode", "dontAsk",
            "--name", "o/n#7 \(request.run.role.name)"
        ])
    }

    @Test func pinnedModelPassesItsFullIDToTheCLI() {
        let request = request(in: URL(filePath: "/tmp/x"), model: .opus5_6)
        let arguments = DefaultAgentRunner.arguments(for: request)
        let index = arguments.firstIndex(of: "--model")
        #expect(index.map { arguments[$0 + 1] } == "claude-opus-5-6")
    }

    @Test(arguments: [false, true])
    func effortFollowsTheModel(resume: Bool) {
        let request = request(
            in: URL(filePath: "/tmp/x"),
            resume: resume,
            effort: .high
        )
        let arguments = DefaultAgentRunner.arguments(for: request)
        let index = arguments.firstIndex(of: "--model")
        #expect(
            index.map { Array(arguments[($0 + 2)...($0 + 3)]) }
                == ["--effort", "high"]
        )
    }

    @Test func runWithoutEffortGetsNoFlag() {
        let request = request(in: URL(filePath: "/tmp/x"))
        let arguments = DefaultAgentRunner.arguments(for: request)
        #expect(!arguments.contains("--effort"))
    }

    @Test func resumeUsesResumeFlag() {
        let request = request(in: URL(filePath: "/tmp/x"), resume: true)
        let arguments = DefaultAgentRunner.arguments(for: request)
        let sessionID = request.run.sessionID.uuidString.lowercased()
        #expect(arguments.contains("--resume"))
        #expect(arguments.contains(sessionID))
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
            home: "/Users/x"
        )
        let path = environment["PATH"] ?? ""
        #expect(path.hasPrefix("/Users/x/.local/bin"))
        #expect(path.contains("/opt/homebrew/bin"))
        #expect(environment["GH_TOKEN"] == "abc")
    }

    @Test func environmentWithoutATokenHasNoGHToken() {
        let environment = DefaultAgentRunner.environment(
            token: nil,
            home: "/Users/x"
        )
        #expect(environment["PATH"] != nil)
        #expect(environment["GH_TOKEN"] == nil)
    }

    @Test func sessionStateFindsTheSessionAndMapsStates() {
        let id = UUID()
        let lower = id.uuidString.lowercased()
        func json(_ state: String) -> String {
            #"[{"id":"zzzzzzzz","sessionId":"\#(UUID())","state":"done"},"#
                + #"{"id":"ab12cd34","sessionId":"\#(lower)","#
                + #""state":\#(state)}]"#
        }
        let done = DefaultAgentRunner.sessionState(
            in: json(#""done""#),
            shortID: "ab12cd34"
        )
        #expect(
            done == BackgroundSession(
                id: "ab12cd34",
                sessionID: id,
                state: .done
            )
        )
        #expect(
            DefaultAgentRunner.sessionState(
                in: json(#""blocked""#),
                shortID: "ab12cd34"
            )?.state == .done
        )
        #expect(
            DefaultAgentRunner.sessionState(
                in: json(#""stopped""#),
                shortID: "ab12cd34"
            )?.state == .stopped
        )
        #expect(
            DefaultAgentRunner.sessionState(
                in: json("null"),
                shortID: "ab12cd34"
            )?.state == .running
        )
        #expect(
            DefaultAgentRunner.sessionState(in: "[]", shortID: "ab12cd34")
                == nil
        )
        #expect(
            DefaultAgentRunner.sessionState(in: "nope", shortID: "ab12cd34")
                == nil
        )
    }

    @Test func sessionStateMapsFailedAndIdle() {
        let id = UUID().uuidString.lowercased()
        func session(_ rest: String) -> BackgroundSession? {
            DefaultAgentRunner.sessionState(
                in: #"[{"id":"ab12cd34","sessionId":"\#(id)","#
                    + rest + "}]",
                shortID: "ab12cd34"
            )
        }
        #expect(session(#""state":"failed""#)?.state == .failed)
        #expect(
            session(#""state":"working","status":"idle""#)?.isIdle == true
        )
        #expect(session(#""state":"working""#)?.isIdle == false)
    }

    @Test func sessionStateIgnoresOtherIDs() {
        let json = #"[{"id":"zzzzzzzz","sessionId":"\#(UUID())","#
            + #""state":"done"}]"#
        #expect(
            DefaultAgentRunner.sessionState(in: json, shortID: "ab12cd34")
                == nil
        )
    }

    @Test func sessionStateSkipsInteractiveSessionsWithoutID() {
        let id = UUID()
        let lower = id.uuidString.lowercased()
        let json = #"[{"kind":"interactive","name":"x","pid":1,"#
            + #""sessionId":"\#(UUID())","startedAt":1,"status":"idle","#
            + #""cwd":"/a","state":null},"#
            + #"{"id":"ab12cd34","sessionId":"\#(lower)","state":"done"}]"#
        #expect(
            DefaultAgentRunner.sessionState(in: json, shortID: "ab12cd34")
                == BackgroundSession(
                    id: "ab12cd34",
                    sessionID: id,
                    state: .done
                )
        )
        let onlyInteractive = #"[{"kind":"interactive","pid":1,"#
            + #""sessionId":"\#(lower)","state":null}]"#
        #expect(
            DefaultAgentRunner.sessionState(
                in: onlyInteractive,
                shortID: "ab12cd34"
            ) == nil
        )
    }

    @Test func shortIDIsReadFromTheLaunchOutput() {
        let sample = """
        backgrounded · 0753b9cc · pm-bgtest
          claude agents             list sessions
          claude attach 0753b9cc    open in this terminal
          claude logs 0753b9cc      show recent output
          claude stop 0753b9cc      stop this session
        """
        #expect(
            DefaultAgentRunner.shortID(inLaunchOutput: sample) == "0753b9cc"
        )
    }

    @Test func shortIDIsNilWithoutTheBackgroundedLine() {
        #expect(DefaultAgentRunner.shortID(inLaunchOutput: "") == nil)
        #expect(
            DefaultAgentRunner.shortID(inLaunchOutput: "something else")
                == nil
        )
    }

    @Test func startPassesTheTokenToTheLaunch() async {
        let folder = tempFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let request = request(in: folder)
        let process = process(for: request)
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
        let process = process(for: request)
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
            logs: MockLogStore(logs: [Self.realSessionID: entries])
        )
        let events = await finish(runner, request)
        #expect(events.first == .started(sessionID: Self.realSessionID))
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
        #expect(await process.calls.contains("claude stop ab12cd34"))
    }

    @Test func resultUsesTheFullAssistantText() async {
        let folder = tempFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let request = request(in: folder)
        let process = process(for: request)
        await process.setOutput(
            output(agentsJSON(request, state: "done")),
            for: Self.agentsKey
        )
        let full = String(repeating: "x", count: 500) + "\nPM-DECISION: code"
        let entries = [
            LogEntry(id: 0, date: nil, kind: .assistant, text: "xxx…")
        ]
        let store = MockLogStore(logs: [Self.realSessionID: entries])
        await store.setLastAssistantText(full, for: Self.realSessionID)
        let runner = runner(process, folder: folder, logs: store)
        let events = await finish(runner, request)
        guard case .finished(let outcome) = events.last else {
            Testing.Issue.record("No finished event")
            return
        }
        #expect(outcome.resultText == full)
    }

    @Test func blockedSessionFinishesTheRun() async {
        let folder = tempFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let request = request(in: folder)
        let process = process(for: request)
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
        #expect(outcome.exitCode == 0)
        #expect(await process.calls.contains("claude stop ab12cd34"))
    }

    @Test func idleWorkingSessionFinishesAfterThreePolls() async {
        let folder = tempFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let request = request(in: folder)
        let process = process(for: request)
        let idle = output(
            agentsJSON(request, state: "working", status: "idle")
        )
        await process.setSequence([idle, idle, idle], for: Self.agentsKey)
        let events = await finish(runner(process, folder: folder), request)
        guard case .finished(let outcome) = events.last else {
            Testing.Issue.record("No finished event")
            return
        }
        #expect(outcome.exitCode == 0)
        let calls = await process.calls
        #expect(calls.filter { $0 == Self.agentsKey }.count == 3)
        #expect(calls.contains("claude stop ab12cd34"))
    }

    @Test func idleThatResumesWorkResetsTheCount() async {
        let folder = tempFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let request = request(in: folder)
        let process = process(for: request)
        let idle = output(
            agentsJSON(request, state: "working", status: "idle")
        )
        let busy = output(agentsJSON(request, state: "working"))
        await process.setSequence(
            [idle, idle, busy, idle, idle, idle],
            for: Self.agentsKey
        )
        let events = await finish(runner(process, folder: folder), request)
        guard case .finished(let outcome) = events.last else {
            Testing.Issue.record("No finished event")
            return
        }
        #expect(outcome.exitCode == 0)
        let polls = await process.calls.filter { $0 == Self.agentsKey }
        #expect(polls.count == 6)
    }

    @Test func failedSessionFailsTheRun() async {
        let folder = tempFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let request = request(in: folder)
        let process = process(for: request)
        await process.setOutput(
            output(agentsJSON(request, state: "failed")),
            for: Self.agentsKey
        )
        let events = await finish(runner(process, folder: folder), request)
        guard case .finished(let outcome) = events.last else {
            Testing.Issue.record("No finished event")
            return
        }
        #expect(outcome.exitCode == 1)
        let expected = AgentError.sessionFailed.localizedDescription
        #expect(outcome.resultText == expected)
        #expect(await process.calls.contains("claude stop ab12cd34"))
    }

    @Test func stoppedSessionExitsWithOne() async {
        let folder = tempFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let request = request(in: folder)
        let process = process(for: request)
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
        let stops = await process.calls.filter {
            $0 == "claude stop ab12cd34"
        }
        #expect(stops.count <= 1)
    }

    @Test func runningThenDoneKeepsPolling() async {
        let folder = tempFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let request = request(in: folder)
        let process = process(for: request)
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
        let process = process(for: request)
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
        let stops = await process.calls.filter {
            $0 == "claude stop ab12cd34"
        }
        #expect(stops.count <= 1)
        #expect(!stops.isEmpty)
    }

    @Test func launchFailureFinishesWithTheError() async {
        let folder = tempFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let request = request(in: folder)
        let process = process(for: request)
        await process.setOutput(
            ProcessOutput(status: 1, stdout: "", stderr: "boom"),
            for: launchKey(request)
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
        let request = request(in: folder)
        let process = process(for: request)
        await process.setOutput(output("[]"), for: Self.agentsKey)
        let runner = runner(
            process,
            folder: folder,
            startGrace: .milliseconds(50)
        )
        let events = await finish(runner, request)
        guard case .finished(let outcome) = events.last else {
            Testing.Issue.record("No finished event")
            return
        }
        #expect(outcome.exitCode == -1)
        #expect(outcome.resultText.contains("session not found"))
    }

    @Test func launchWithoutShortIDFails() async {
        let folder = tempFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let request = request(in: folder)
        let process = MockProcessRunner(
            outputs: [launchKey(request): output("something else")]
        )
        let events = await finish(runner(process, folder: folder), request)
        guard case .finished(let outcome) = events.last else {
            Testing.Issue.record("No finished event")
            return
        }
        #expect(outcome.exitCode == -1)
        #expect(outcome.resultText.contains("did not report"))
        #expect(!(await process.calls.contains(Self.agentsKey)))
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
        let process = process(for: first)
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
