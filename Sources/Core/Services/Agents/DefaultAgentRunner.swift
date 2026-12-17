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
    private let guardScript: URL?
    private let buildScript: URL?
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

    /// `guardScript` and `buildScript` default to the bundled
    /// `agent-path-guard.sh` and `agent-xcodebuild.sh`.
    public init(
        runner: any ProcessRunner = DefaultProcessRunner(),
        locator: any ExecutableLocator = DefaultExecutableLocator(),
        guardScript: URL? = Bundle.main.url(
            forResource: "agent-path-guard",
            withExtension: "sh"
        ),
        buildScript: URL? = Bundle.main.url(
            forResource: "agent-xcodebuild",
            withExtension: "sh"
        ),
        paths: AppPaths = .standard,
        tokens: (any TokenProvider)? = nil,
        logs: any LogStore = DefaultLogStore(),
        pollInterval: Duration = .seconds(5),
        startGrace: Duration = .seconds(60)
    ) {
        self.runner = runner
        self.locator = locator
        self.guardScript = guardScript
        self.buildScript = buildScript
        self.paths = paths
        self.tokens = tokens
        self.logs = logs
        self.pollInterval = pollInterval
        self.startGrace = startGrace
    }

    /// The sandbox can't reach the keychain, so gh needs `GH_TOKEN`; a GUI
    /// app's PATH lacks Homebrew, so the path guard couldn't find jq.
    /// `PM_XCODEBUILD` names the only wrapper allowed to build.
    public nonisolated static func environment(
        token: String?,
        home: String,
        buildScript: String?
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
        if let buildScript { environment["PM_XCODEBUILD"] = buildScript }
        return environment
    }

    public nonisolated static func arguments(
        for request: AgentRunRequest
    ) -> [String] {
        let run = request.run
        let name = run.issueNumber.map { "\(run.repositoryID)#\($0)" }
            ?? run.repositoryID
        return [
            "--bg", request.prompt,
            "--model", request.run.model.cliName,
            "--settings", request.settingsFile.path,
            request.resume ? "--resume" : "--session-id",
            request.run.sessionID.uuidString.lowercased(),
            "--permission-mode", "dontAsk",
            "--name", "\(name) \(run.role.name)"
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
        let wrapper = installBuildScript()
        do {
            try SandboxSettings().write(
                to: request.settingsFile,
                worktree: request.worktree,
                guardScript: guardScript,
                buildScript: wrapper,
                extraFolders: request.localGitDirectory.map { [$0] } ?? [],
                unixSockets: socket.map { [$0] } ?? []
            )
        } catch {
            return Self.failed(.launchFailed(error.localizedDescription))
        }
        let environment = Self.environment(
            token: token,
            home: FileManager.default.homeDirectoryForCurrentUser.path,
            buildScript: wrapper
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
        } catch {
            return abandon(key, .launchFailed(error.localizedDescription))
        }
        let (stream, continuation) = AsyncStream<AgentEvent>.makeStream()
        let runID = request.run.id
        continuation.onTermination = { reason in
            guard case .cancelled = reason else { return }
            Task { await self.stop(runID: runID) }
        }
        continuation.yield(.started(sessionID: request.run.sessionID))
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

    /// Parses `claude agents --json` for the session with this id.
    public nonisolated static func sessionState(
        in json: String,
        sessionID: UUID
    ) -> BackgroundSession? {
        let wanted = sessionID.uuidString.lowercased()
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
        guard let match = sessions.first(
            where: { $0.sessionId.lowercased() == wanted }
        ) else { return nil }
        // Interactive sessions have no id; background ones always do.
        guard let id = match.id else { return nil }
        let state: BackgroundState = switch match.state {
        case "done": .done
        case "stopped": .stopped
        case "blocked": .waiting
        default: .running
        }
        return BackgroundSession(id: id, state: state)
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

    /// Copies the wrapper next to the app's data, outside every worktree, so
    /// agents can't edit it. Returns its path, or nil to run without builds.
    private func installBuildScript() -> String? {
        guard let buildScript else { return nil }
        let target = paths.bin.appending(path: "agent-xcodebuild.sh")
        let manager = FileManager.default
        do {
            try manager.createDirectory(
                at: paths.bin,
                withIntermediateDirectories: true
            )
            if manager.fileExists(atPath: target.path) {
                try manager.removeItem(at: target)
            }
            try manager.copyItem(at: buildScript, to: target)
            try manager.setAttributes(
                [.posixPermissions: 0o755],
                ofItemAtPath: target.path
            )
            return target.path
        } catch {
            logger.error(
                "Build script install failed: \(error.localizedDescription)"
            )
            return nil
        }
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
        _ request: AgentRunRequest,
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
            return Self.sessionState(
                in: output.stdout,
                sessionID: request.run.sessionID
            )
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
        let follow = Task {
            let updates = await logs.follow(
                sessionID: request.run.sessionID,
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
        var exitCode: Int32 = -1
        var failure: AgentError?
        while true {
            do {
                try await Task.sleep(for: pollInterval)
            } catch {
                break
            }
            guard let session = await sessionNow(request, key: key) else {
                if ContinuousClock.now - launchedAt > startGrace {
                    failure = .launchFailed("session not found")
                    break
                }
                continue
            }
            if let entry = active[key], entry.shortID == nil {
                active[key]?.shortID = session.id
                if entry.pendingStop {
                    await runStop(session.id, entry)
                }
            }
            switch session.state {
            case .running:
                continue
            case .done:
                exitCode = 0
            case .stopped:
                exitCode = 1
            case .waiting:
                logger.error("Agent is waiting for input; stopping it")
                if let entry = active[key] {
                    await runStop(session.id, entry)
                }
                exitCode = 1
            }
            break
        }
        watchdog.cancel()
        ingest(
            await logs.entries(
                sessionID: request.run.sessionID,
                worktree: request.worktree
            ),
            key: key,
            continuation: continuation
        )
        follow.cancel()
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
