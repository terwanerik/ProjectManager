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
    private let tokens: (any TokenProvider)?
    private var activity: (any NSObjectProtocol)?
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
        paths: AppPaths = .standard,
        tokens: (any TokenProvider)? = nil
    ) {
        self.runner = runner
        self.locator = locator
        self.guardScript = guardScript
        self.paths = paths
        self.tokens = tokens
    }

    /// The sandbox can't reach the keychain, so gh needs `GH_TOKEN`; a GUI
    /// app's PATH lacks Homebrew, so the path guard couldn't find jq.
    public nonisolated static func environment(
        token: String?,
        home: String
    ) -> [String: String] {
        var environment = [
            "PATH": [
                "\(home)/.local/bin",
                "/opt/homebrew/bin",
                "/opt/homebrew/sbin",
                "/usr/local/bin",
                "/usr/bin",
                "/bin",
                "/usr/sbin",
                "/sbin"
            ].joined(separator: ":")
        ]
        if let token, !token.isEmpty { environment["GH_TOKEN"] = token }
        return environment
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
        let token = await currentToken()
        let socket = await gpgAgentSocket()
        do {
            try SandboxSettings().write(
                to: request.settingsFile,
                worktree: request.worktree,
                guardScript: guardScript,
                extraFolders: request.localGitDirectory.map { [$0] } ?? [],
                unixSockets: socket.map { [$0] } ?? []
            )
        } catch {
            return Self.failed(.launchFailed(error.localizedDescription))
        }
        let process = runner.stream(
            executable,
            arguments: Self.arguments(for: request),
            directory: request.worktree,
            environment: Self.environment(
                token: token,
                home: FileManager.default.homeDirectoryForCurrentUser.path
            )
        )
        active[key] = Active(
            runID: request.run.id,
            terminate: process.terminate
        )
        beginActivityIfNeeded()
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

    private func beginActivityIfNeeded() {
        guard activity == nil else { return }
        activity = ProcessInfo.processInfo.beginActivity(
            options: [.userInitiated, .idleSystemSleepDisabled],
            reason: "Agent run"
        )
    }

    private func endActivityIfIdle() {
        guard active.isEmpty, let activity else { return }
        ProcessInfo.processInfo.endActivity(activity)
        self.activity = nil
    }

    private func currentToken() async -> String? {
        guard let tokens else { return nil }
        do {
            return try await tokens.token()
        } catch {
            logger.error("Token failed: \(error.localizedDescription)")
            return nil
        }
    }

    /// Starts gpg-agent and returns its socket, so commits can be signed.
    private func gpgAgentSocket() async -> String? {
        let gpgconf: URL
        do {
            gpgconf = try await locator.locate("gpgconf")
        } catch {
            logger.debug("gpgconf not found")
            return nil
        }
        do {
            _ = try await runner.run(
                gpgconf,
                arguments: ["--launch", "gpg-agent"],
                directory: nil,
                environment: nil,
                stdin: nil
            )
            let output = try await runner.run(
                gpgconf,
                arguments: ["--list-dirs", "agent-socket"],
                directory: nil,
                environment: nil,
                stdin: nil
            )
            let socket = output.stdout
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard output.status == 0, !socket.isEmpty else {
                logger.error("gpgconf gave no agent socket")
                return nil
            }
            return socket
        } catch {
            logger.error("gpgconf failed: \(error.localizedDescription)")
            return nil
        }
    }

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
        endActivityIfIdle()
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
