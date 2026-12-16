import Foundation
import OSLog

/// Runs `claude -p` headless in a worktree, one run per issue.
public actor DefaultAgentRunner: AgentRunner {
    nonisolated private struct Active {
        let runID: UUID
        let terminate: @Sendable () -> Void
    }

    private let runner: any ProcessRunner
    private let locator: any ExecutableLocator
    private let guardScript: URL?
    private let paths: AppPaths
    private var active: [String: Active] = [:]
    private var timedOut: Set<UUID> = []
    private let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "App",
        category: "AgentRunner"
    )

    /// `guardScript` defaults to the bundled `agent-path-guard.sh`.
    public init(
        runner: any ProcessRunner = DefaultProcessRunner(),
        locator: any ExecutableLocator = DefaultExecutableLocator(),
        guardScript: URL? = Bundle.main.url(
            forResource: "agent-path-guard",
            withExtension: "sh"
        ),
        paths: AppPaths = .standard
    ) {
        self.runner = runner
        self.locator = locator
        self.guardScript = guardScript
        self.paths = paths
    }

    public nonisolated static func arguments(
        for request: AgentRunRequest
    ) -> [String] {
        [
            "-p", request.prompt,
            "--output-format", "stream-json",
            "--verbose",
            "--model", request.run.model.cliName,
            "--settings", request.settingsFile.path,
            request.resume ? "--resume" : "--session-id",
            request.run.sessionID.uuidString.lowercased(),
            "--permission-mode", "acceptEdits",
            "--permission-prompts", "none"
        ]
    }

    public func start(
        _ request: AgentRunRequest
    ) async -> AsyncStream<AgentEvent> {
        let key = Self.key(for: request.run)
        guard active[key] == nil else {
            return Self.failed(.alreadyRunning)
        }
        guard let guardScript else {
            assertionFailure("agent-path-guard.sh is missing from the bundle")
            return Self.failed(.launchFailed("agent-path-guard.sh is missing"))
        }
        let executable: URL
        do {
            executable = try await locator.locate("claude")
        } catch {
            return Self.failed(.claudeNotFound)
        }
        // A second start may have won while locating.
        guard active[key] == nil else {
            return Self.failed(.alreadyRunning)
        }
        do {
            try SandboxSettings().write(
                to: request.settingsFile,
                worktree: request.worktree,
                guardScript: guardScript,
                extraFolders: [paths.clone(for: request.run.repositoryID)]
            )
        } catch {
            return Self.failed(.launchFailed(error.localizedDescription))
        }
        let process = runner.stream(
            executable,
            arguments: Self.arguments(for: request),
            directory: request.worktree,
            environment: nil
        )
        active[key] = Active(
            runID: request.run.id,
            terminate: process.terminate
        )
        let (stream, continuation) = AsyncStream<AgentEvent>.makeStream()
        continuation.onTermination = { reason in
            if case .cancelled = reason { process.terminate() }
        }
        let timeLimit = request.timeLimit
        let runID = request.run.id
        let watchdog = Task {
            do {
                try await Task.sleep(for: timeLimit)
            } catch {
                return
            }
            markTimedOut(runID)
            process.terminate()
        }
        Task {
            await pump(
                process,
                request: request,
                key: key,
                watchdog: watchdog,
                continuation: continuation
            )
        }
        logger.info("Started run \(runID, privacy: .public)")
        return stream
    }

    public func stop(runID: UUID) async {
        active.values.first { $0.runID == runID }?.terminate()
    }

    // MARK: Helpers

    private func markTimedOut(_ runID: UUID) {
        timedOut.insert(runID)
    }

    private func pump(
        _ process: ProcessStream,
        request: AgentRunRequest,
        key: String,
        watchdog: Task<Void, Never>,
        continuation: AsyncStream<AgentEvent>.Continuation
    ) async {
        continuation.yield(.started(sessionID: request.run.sessionID))
        var parser = StreamJSONParser()
        var summary: StreamJSONParser.Summary?
        var exitCode: Int32 = -1
        var errorIndex = 0
        for await event in process.events {
            switch event {
            case .line(let line):
                let parsed = parser.parse(line)
                parsed.entries.forEach { continuation.yield(.log($0)) }
                if let result = parsed.result { summary = result }
            case .errorLine(let line):
                errorIndex += 1
                continuation.yield(.log(LogEntry(
                    id: -errorIndex,
                    date: Date(),
                    kind: .error,
                    text: SessionLogParser.truncated(line)
                )))
            case .exit(let code):
                exitCode = code
            }
        }
        watchdog.cancel()
        active[key] = nil
        let didTimeOut = timedOut.remove(request.run.id) != nil
        continuation.yield(.finished(AgentOutcome(
            exitCode: exitCode,
            resultText: summary?.text ?? "",
            costUSD: summary?.costUSD,
            timedOut: didTimeOut
        )))
        continuation.finish()
        logger.info("Finished run \(request.run.id, privacy: .public)")
    }

    private nonisolated static func key(for run: AgentRun) -> String {
        run.issueNumber.map { "\(run.repositoryID)#\($0)" }
            ?? "\(run.repositoryID)@\(run.id)"
    }

    /// A stream that explains the failure and ends. Starting never throws.
    private nonisolated static func failed(
        _ error: AgentError
    ) -> AsyncStream<AgentEvent> {
        AsyncStream { continuation in
            continuation.yield(.log(LogEntry(
                id: 0,
                date: Date(),
                kind: .error,
                text: error.localizedDescription
            )))
            continuation.yield(.finished(AgentOutcome(
                exitCode: -1,
                resultText: error.localizedDescription,
                costUSD: nil,
                timedOut: false
            )))
            continuation.finish()
        }
    }
}
