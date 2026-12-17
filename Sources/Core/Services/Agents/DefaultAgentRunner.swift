import Foundation
import OSLog

/// Runs `claude --bg` background sessions in a worktree, one run per issue.
public actor DefaultAgentRunner: AgentRunner {
    nonisolated private struct Active {
        let runID: UUID
        let executable: URL
        let environment: [String: String]
        var shortID: String?
        var pendingStop = false
        var yielded = 0
        var lastAssistant = ""
    }

    nonisolated private struct SessionDTO: Decodable {
        let id: String?
        let sessionId: String
        let state: String?
    }

    private let runner: any ProcessRunner
    private let locator: any ExecutableLocator
    private let paths: AppPaths
    private let tokens: (any TokenProvider)?
    private let logs: any LogStore
    private let pollInterval: Duration
    private let startGrace: Duration
    private var activity: (any NSObjectProtocol)?
    private var active: [String: Active] = [:]
    private var timedOut: Set<UUID> = []
    private let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "App",
        category: "AgentRunner"
    )

    public init(
        runner: any ProcessRunner = DefaultProcessRunner(),
        locator: any ExecutableLocator = DefaultExecutableLocator(),
        paths: AppPaths = .standard,
        tokens: (any TokenProvider)? = nil,
        logs: any LogStore = DefaultLogStore(),
        pollInterval: Duration = .seconds(5),
        startGrace: Duration = .seconds(60)
    ) {
        self.runner = runner
        self.locator = locator
        self.paths = paths
        self.tokens = tokens
        self.logs = logs
        self.pollInterval = pollInterval
        self.startGrace = startGrace
    }

    /// A GUI app can't read the keychain for gh, so it gets `GH_TOKEN`; its
    /// PATH lacks Homebrew, so the agent gets a full one.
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
        let run = request.run
        let name = run.issueNumber.map { "\(run.repositoryID)#\($0)" }
            ?? run.repositoryID
        var arguments = [
            "--bg", request.prompt,
            "--model", request.run.model.cliName,
            "--settings", request.settingsFile.path,
            // The user's own plugins and hooks must not run in agent
            // sessions: a user Stop hook resumed a finished session.
            "--setting-sources", "project,local"
        ]
        // `--bg` picks its own session id and ignores `--session-id`.
        if request.resume {
            arguments += ["--resume", run.sessionID.uuidString.lowercased()]
        }
        arguments += [
            "--permission-mode", "dontAsk",
            "--name", "\(name) \(run.role.name)"
        ]
        return arguments
    }

    /// The short session id `claude --bg` prints:
    /// "backgrounded · <id> · <name>".
    public nonisolated static func shortID(
        inLaunchOutput output: String
    ) -> String? {
        let line = output
            .split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .first { $0.hasPrefix("backgrounded") }
        guard let line else { return nil }
        let parts = line.split(
            separator: "·",
            omittingEmptySubsequences: false
        )
        guard parts.count > 1 else { return nil }
        let id = parts[1].trimmingCharacters(in: .whitespaces)
        return id.isEmpty ? nil : id
    }

    public func start(
        _ request: AgentRunRequest
    ) async -> AsyncStream<AgentEvent> {
        let key = Self.key(for: request.run)
        guard active[key] == nil else {
            return Self.failed(.alreadyRunning)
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
        do {
            try SandboxSettings().write(to: request.settingsFile)
        } catch {
            return Self.failed(.launchFailed(error.localizedDescription))
        }
        let environment = Self.environment(
            token: token,
            home: FileManager.default.homeDirectoryForCurrentUser.path
        )
        active[key] = Active(
            runID: request.run.id,
            executable: executable,
            environment: environment
        )
        beginActivityIfNeeded()
        let launchedAt = ContinuousClock.now
        do {
            let output = try await runner.run(
                executable,
                arguments: Self.arguments(for: request),
                directory: request.worktree,
                environment: environment,
                stdin: nil
            )
            guard output.status == 0 else {
                return abandon(
                    key,
                    .launchFailed(
                        output.stderr.trimmingCharacters(
                            in: .whitespacesAndNewlines
                        )
                    )
                )
            }
            guard let shortID = Self.shortID(
                inLaunchOutput: output.stdout
            ) else {
                return abandon(
                    key,
                    .launchFailed(
                        "Claude did not report the background session."
                    )
                )
            }
            active[key]?.shortID = shortID
            // A stop requested while launching can run now.
            if let entry = active[key], entry.pendingStop {
                await runStop(shortID, entry)
            }
        } catch {
            return abandon(key, .launchFailed(error.localizedDescription))
        }
        let (stream, continuation) = AsyncStream<AgentEvent>.makeStream()
        let runID = request.run.id
        continuation.onTermination = { reason in
            guard case .cancelled = reason else { return }
            Task { await self.stop(runID: runID) }
        }
        let timeLimit = request.timeLimit
        let watchdog = Task {
            do {
                try await Task.sleep(for: timeLimit)
            } catch {
                return
            }
            await self.timeOut(runID)
        }
        Task {
            await monitor(
                request,
                key: key,
                launchedAt: launchedAt,
                watchdog: watchdog,
                continuation: continuation
            )
        }
        logger.info("Started run \(runID, privacy: .public)")
        return stream
    }

    public func stop(runID: UUID) async {
        guard let key = active.first(
            where: { $0.value.runID == runID }
        )?.key else { return }
        await requestStop(key)
    }

    /// Parses `claude agents --json` for the session with this short id.
    public nonisolated static func sessionState(
        in json: String,
        shortID: String
    ) -> BackgroundSession? {
        let sessions: [SessionDTO]
        do {
            sessions = try JSONDecoder().decode(
                [SessionDTO].self,
                from: Data(json.utf8)
            )
        } catch {
            Logger(
                subsystem: Bundle.main.bundleIdentifier ?? "App",
                category: "AgentRunner"
            ).error("Bad agents JSON: \(error.localizedDescription)")
            return nil
        }
        // Interactive sessions have no id, so they never match.
        guard
            let match = sessions.first(where: { $0.id == shortID }),
            let sessionID = UUID(uuidString: match.sessionId)
        else { return nil }
        let state: BackgroundState = switch match.state {
        case "done": .done
        case "stopped": .stopped
        // dontAsk can't wait on a prompt: blocked means the turn ended
        // needing the user, after the agent's work (e.g. its PR) is out.
        case "blocked": .done
        default: .running
        }
        return BackgroundSession(
            id: shortID,
            sessionID: sessionID,
            state: state
        )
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

    private func timeOut(_ runID: UUID) async {
        timedOut.insert(runID)
        await stop(runID: runID)
    }

    /// Stops the session, or remembers to once its short id is known.
    private func requestStop(_ key: String) async {
        guard let entry = active[key] else { return }
        guard let shortID = entry.shortID else {
            active[key]?.pendingStop = true
            return
        }
        await runStop(shortID, entry)
    }

    private func runStop(_ shortID: String, _ entry: Active) async {
        do {
            let output = try await runner.run(
                entry.executable,
                arguments: ["stop", shortID],
                directory: nil,
                environment: entry.environment,
                stdin: nil
            )
            if output.status != 0 {
                logger.error("Stop failed: \(output.stderr)")
            }
        } catch {
            logger.error("Stop failed: \(error.localizedDescription)")
        }
    }

    private func ingest(
        _ entries: [LogEntry],
        key: String,
        continuation: AsyncStream<AgentEvent>.Continuation
    ) {
        guard var entry = active[key], entries.count > entry.yielded else {
            return
        }
        for item in entries[entry.yielded...] {
            continuation.yield(.log(item))
            if item.kind == .assistant { entry.lastAssistant = item.text }
        }
        entry.yielded = entries.count
        active[key] = entry
    }

    private func sessionNow(
        key: String
    ) async -> BackgroundSession? {
        guard let entry = active[key] else { return nil }
        do {
            let output = try await runner.run(
                entry.executable,
                arguments: ["agents", "--json", "--all"],
                directory: nil,
                environment: entry.environment,
                stdin: nil
            )
            guard output.status == 0 else {
                logger.error("agents failed: \(output.stderr)")
                return nil
            }
            guard let shortID = entry.shortID else { return nil }
            return Self.sessionState(in: output.stdout, shortID: shortID)
        } catch {
            logger.error("agents failed: \(error.localizedDescription)")
            return nil
        }
    }

    private func monitor(
        _ request: AgentRunRequest,
        key: String,
        launchedAt: ContinuousClock.Instant,
        watchdog: Task<Void, Never>,
        continuation: AsyncStream<AgentEvent>.Continuation
    ) async {
        var follow: Task<Void, Never>?
        var sessionID: UUID?
        var exitCode: Int32 = -1
        var failure: AgentError?
        while true {
            do {
                try await Task.sleep(for: pollInterval)
            } catch {
                break
            }
            guard let session = await sessionNow(key: key) else {
                if ContinuousClock.now - launchedAt > startGrace {
                    failure = .launchFailed("session not found")
                    break
                }
                continue
            }
            if sessionID == nil {
                let id = session.sessionID
                sessionID = id
                continuation.yield(.started(sessionID: id))
                follow = Task {
                    let updates = await logs.follow(
                        sessionID: id,
                        worktree: request.worktree
                    )
                    for await entries in updates {
                        self.ingest(
                            entries,
                            key: key,
                            continuation: continuation
                        )
                    }
                }
            }
            switch session.state {
            case .running:
                continue
            case .done:
                exitCode = 0
            case .stopped:
                exitCode = 1
            }
            break
        }
        watchdog.cancel()
        if let sessionID {
            ingest(
                await logs.entries(
                    sessionID: sessionID,
                    worktree: request.worktree
                ),
                key: key,
                continuation: continuation
            )
        }
        follow?.cancel()
        let text = active[key]?.lastAssistant ?? ""
        active[key] = nil
        endActivityIfIdle()
        let didTimeOut = timedOut.remove(request.run.id) != nil
        if let failure {
            continuation.yield(.log(LogEntry(
                id: -1,
                date: Date(),
                kind: .error,
                text: failure.localizedDescription
            )))
        }
        continuation.yield(.finished(AgentOutcome(
            exitCode: exitCode,
            resultText: failure?.localizedDescription ?? text,
            costUSD: nil,
            timedOut: didTimeOut
        )))
        continuation.finish()
        logger.info("Finished run \(request.run.id, privacy: .public)")
    }

    /// Clears a run that never launched and returns its failed stream.
    private func abandon(
        _ key: String,
        _ error: AgentError
    ) -> AsyncStream<AgentEvent> {
        active[key] = nil
        endActivityIfIdle()
        logger.error("Launch failed: \(error.localizedDescription)")
        return Self.failed(error)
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
