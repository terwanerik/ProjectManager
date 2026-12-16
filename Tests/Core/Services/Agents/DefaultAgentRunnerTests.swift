import Foundation
import Testing
@testable import ProjectManager

/// A process that never ends on its own; `terminate` exits it with 15.
nonisolated private struct HangingProcessRunner: ProcessRunner {
    func run(
        _ executable: URL,
        arguments: [String],
        directory: URL?,
        environment: [String: String]?,
        stdin: String?
    ) async throws(ProcessError) -> ProcessOutput {
        ProcessOutput(status: 0, stdout: "", stderr: "")
    }

    func stream(
        _ executable: URL,
        arguments: [String],
        directory: URL?,
        environment: [String: String]?
    ) -> ProcessStream {
        let (events, continuation) = AsyncStream<ProcessEvent>.makeStream()
        return ProcessStream(
            events: events,
            terminate: {
                continuation.yield(.exit(15))
                continuation.finish()
            }
        )
    }
}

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
        tokens: (any TokenProvider)? = nil
    ) -> DefaultAgentRunner {
        DefaultAgentRunner(
            runner: process,
            locator: locator,
            guardScript: folder.appending(path: "agent-path-guard.sh"),
            paths: AppPaths(root: folder),
            tokens: tokens
        )
    }

    @Test func argumentsForANewRun() {
        let request = request(in: URL(filePath: "/tmp/x"))
        let sessionID = request.run.sessionID.uuidString.lowercased()
        #expect(DefaultAgentRunner.arguments(for: request) == [
            "-p", "Do the thing",
            "--output-format", "stream-json",
            "--verbose",
            "--model", "claude-opus-5-5",
            "--settings", "/tmp/x/settings.json",
            "--session-id", sessionID,
            "--permission-mode", "acceptEdits",
            "--permission-prompts", "none"
        ])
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

    @Test func startPassesTheTokenToTheProcess() async {
        let folder = tempFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let process = MockProcessRunner()
        let runner = runner(
            process,
            folder: folder,
            tokens: MockTokenProvider(token: "secret")
        )
        for await _ in await runner.start(request(in: folder)) {}
        let environments = process.streamEnvironments
        #expect(environments.count == 1)
        #expect(environments.first??["GH_TOKEN"] == "secret")
    }

    @Test func resumeUsesResumeFlag() {
        let request = request(in: URL(filePath: "/tmp/x"), resume: true)
        let arguments = DefaultAgentRunner.arguments(for: request)
        #expect(arguments.contains("--resume"))
        #expect(!arguments.contains("--session-id"))
    }

    @Test func streamsLogsAndFinishes() async {
        let folder = tempFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let lines = [
            #"{"type":"assistant","message":{"content":"#
                + #"[{"type":"text","text":"Hi"}]}}"#,
            #"{"type":"result","result":"Done","total_cost_usd":0.5}"#
        ]
        let runner = runner(
            MockProcessRunner(streamLines: lines),
            folder: folder
        )
        let request = request(in: folder)
        var events: [AgentEvent] = []
        for await event in await runner.start(request) { events.append(event) }
        #expect(events.first == .started(sessionID: request.run.sessionID))
        guard case .finished(let outcome) = events.last else {
            Testing.Issue.record("No finished event")
            return
        }
        #expect(outcome.exitCode == 0)
        #expect(outcome.resultText == "Done")
        #expect(outcome.costUSD == 0.5)
        #expect(!outcome.timedOut)
        let logs = events.compactMap { event -> LogEntry? in
            if case .log(let entry) = event { entry } else { nil }
        }
        #expect(logs.first?.text == "Hi")
        #expect(
            FileManager.default.fileExists(atPath: request.settingsFile.path)
        )
    }

    @Test func refusesASecondRunForTheSameIssue() async {
        let folder = tempFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let runner = runner(HangingProcessRunner(), folder: folder)
        let first = request(in: folder, timeLimit: .seconds(5))
        // Dropping a stream cancels its run, so keep it alive.
        let firstStream = await runner.start(first)
        var events: [AgentEvent] = []
        let second = request(in: folder, timeLimit: .seconds(5))
        for await event in await runner.start(second) {
            events.append(event)
        }
        guard case .finished(let outcome) = events.last else {
            Testing.Issue.record("No finished event")
            return
        }
        #expect(outcome.exitCode == -1)
        let expected = AgentError.alreadyRunning.localizedDescription
        #expect(outcome.resultText == expected)
        await runner.stop(runID: first.run.id)
        for await _ in firstStream {}
    }

    @Test func differentIssuesRunTogether() async {
        let folder = tempFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let runner = runner(HangingProcessRunner(), folder: folder)
        let one = request(issue: 1, in: folder, timeLimit: .seconds(5))
        let two = request(issue: 2, in: folder, timeLimit: .seconds(5))
        let streamOne = await runner.start(one)
        var events: [AgentEvent] = []
        let stream = await runner.start(two)
        await runner.stop(runID: one.run.id)
        await runner.stop(runID: two.run.id)
        for await event in stream { events.append(event) }
        for await _ in streamOne {}
        #expect(events.first == .started(sessionID: two.run.sessionID))
    }

    @Test func stopTerminatesTheProcess() async {
        let folder = tempFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let runner = runner(HangingProcessRunner(), folder: folder)
        let request = request(in: folder)
        let stream = await runner.start(request)
        await runner.stop(runID: request.run.id)
        var outcome: AgentOutcome?
        for await event in stream {
            if case .finished(let value) = event { outcome = value }
        }
        #expect(outcome?.exitCode == 15)
        #expect(outcome?.timedOut == false)
    }

    @Test func timeLimitTerminatesAndFlagsTimeout() async {
        let folder = tempFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let runner = runner(HangingProcessRunner(), folder: folder)
        let request = request(in: folder, timeLimit: .milliseconds(50))
        var outcome: AgentOutcome?
        for await event in await runner.start(request) {
            if case .finished(let value) = event { outcome = value }
        }
        #expect(outcome?.timedOut == true)
    }

    @Test func missingClaudeFailsTheRun() async {
        let folder = tempFolder()
        let runner = runner(
            MockProcessRunner(),
            folder: folder,
            locator: MockExecutableLocator(error: .notFound("claude"))
        )
        var outcome: AgentOutcome?
        for await event in await runner.start(request(in: folder)) {
            if case .finished(let value) = event { outcome = value }
        }
        #expect(outcome?.exitCode == -1)
        let expected = AgentError.claudeNotFound.localizedDescription
        #expect(outcome?.resultText == expected)
    }
}
