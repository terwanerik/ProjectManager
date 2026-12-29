import Foundation
import OSLog

public actor DefaultCoordinatorService: CoordinatorService {
    private let runner: any ProcessRunner
    private let locator: any ExecutableLocator
    private let settings: any SettingsStore
    private let paths: AppPaths
    private let claudeProjects: URL
    private let pollInterval: Duration
    private var sessionIDs: [String: UUID] = [:]
    private var clones: [String: URL] = [:]
    private let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "App",
        category: "CoordinatorService"
    )

    public init(
        runner: any ProcessRunner,
        locator: any ExecutableLocator,
        settings: any SettingsStore,
        paths: AppPaths,
        claudeProjects: URL = URL.homeDirectory
            .appending(path: ".claude/projects", directoryHint: .isDirectory),
        pollInterval: Duration = .seconds(1)
    ) {
        self.runner = runner
        self.locator = locator
        self.settings = settings
        self.paths = paths
        self.claudeProjects = claudeProjects
        self.pollInterval = pollInterval
    }

    public func isAvailable() async -> Bool {
        do {
            return try await rex(["ls"], directory: nil).status == 0
        } catch {
            return false
        }
    }

    public func open(
        for repository: Repository,
        clone: URL
    ) async throws(CoordinatorError) {
        clones[repository.id] = clone
        let name = Self.sessionName(for: repository)
        let list = try await rex(["ls"], directory: nil)
        if list.stdout.components(separatedBy: .whitespacesAndNewlines)
            .contains(name) { return }
        let sessionID = UUID()
        let claude = try await claudeArguments(
            sessionFlag: "--session-id",
            sessionID: sessionID,
            repository: repository
        )
        let arguments = [
            "new", name, "--json", "--cwd", clone.path, "--"
        ] + claude
        let output = try await rex(arguments, directory: nil)
        guard output.status == 0 else { throw .sendFailed(output.stderr) }
        sessionIDs[repository.id] = sessionID
    }

    public func openInTerminal(
        for repository: Repository,
        clone: URL
    ) async throws(CoordinatorError) -> URL {
        clones[repository.id] = clone
        let known = sessionIDs[repository.id]
        let sessionID = known ?? UUID()
        let claude = try await claudeArguments(
            sessionFlag: known == nil ? "--session-id" : "--resume",
            sessionID: sessionID,
            repository: repository
        )
        sessionIDs[repository.id] = sessionID
        let script = paths.coordinatorScript(for: repository)
        let body = """
            #!/bin/zsh
            cd \(ShellQuoting.quoted(clone.path))
            exec \(claude.map(ShellQuoting.quoted).joined(separator: " "))

            """
        do {
            try FileManager.default.createDirectory(
                at: script.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            do {
                try FileManager.default.removeItem(at: script)
            } catch {
                logger.debug("No old script: \(error.localizedDescription)")
            }
            try body.write(to: script, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes(
                [.posixPermissions: 0o755],
                ofItemAtPath: script.path
            )
        } catch {
            throw .sendFailed(error.localizedDescription)
        }
        return script
    }

    public func send(
        _ text: String,
        to repository: Repository
    ) async throws(CoordinatorError) {
        let name = Self.sessionName(for: repository)
        for arguments in [
            ["send", "-s", name, text],
            ["send-key", "-s", name, "enter"]
        ] {
            let output = try await rex(arguments, directory: nil)
            guard output.status == 0 else {
                throw .sendFailed(output.stderr)
            }
        }
    }

    public func transcript(
        for repository: Repository
    ) async -> AsyncStream<[CoordinatorMessage]> {
        AsyncStream { continuation in
            let task = Task { await self.follow(repository, continuation) }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    // MARK: Internals

    nonisolated static func sessionName(
        for repository: Repository
    ) -> String {
        "pm-\(repository.name.lowercased())"
    }

    nonisolated static func prompt(proposed: URL) -> String {
        "You configure Project Manager for this repository. Edit only "
            + "\(proposed.path). The user applies your changes in the app."
    }

    /// Claude names a project folder after the cwd, every character that is
    /// not a letter or digit replaced by "-" (not verified against docs).
    nonisolated static func projectFolder(for clone: URL) -> String {
        String(clone.path.map { $0.isLetter || $0.isNumber ? $0 : "-" })
    }

    /// The claude command line, shared by Rex and Terminal sessions.
    private func claudeArguments(
        sessionFlag: String,
        sessionID: UUID,
        repository: Repository
    ) async throws(CoordinatorError) -> [String] {
        let loaded: AppSettings
        do {
            loaded = try await settings.load()
        } catch {
            logger.error("Settings unreadable: \(error.localizedDescription)")
            loaded = .defaults
        }
        let chosen = loaded.settings(for: repository.id)
        let model = chosen.model(for: .coordinator).cliName
        let effort = chosen.effort(for: .coordinator).cliName
        let claude: String
        if loaded.claudePath.isEmpty {
            do {
                claude = try await locator.locate("claude").path
            } catch {
                throw .sendFailed(error.localizedDescription)
            }
        } else {
            claude = loaded.claudePath
        }
        return [
            claude,
            "--model", model,
            "--effort", effort,
            sessionFlag, sessionID.uuidString.lowercased(),
            "--append-system-prompt",
            Self.prompt(proposed: paths.proposedSettings)
        ]
    }

    private func rex(
        _ arguments: [String],
        directory: URL?
    ) async throws(CoordinatorError) -> ProcessOutput {
        do {
            let url = try await locator.locate("rex")
            return try await runner.run(
                url,
                arguments: arguments,
                directory: directory,
                environment: nil,
                stdin: nil
            )
        } catch {
            throw .rexUnavailable
        }
    }

    private func follow(
        _ repository: Repository,
        _ continuation: AsyncStream<[CoordinatorMessage]>.Continuation
    ) async {
        var last: [CoordinatorMessage]?
        while !Task.isCancelled {
            let current = await snapshot(repository)
            if current != last {
                last = current
                continuation.yield(current)
            }
            do {
                try await Task.sleep(for: pollInterval)
            } catch {
                break
            }
        }
        continuation.finish()
    }

    private func snapshot(
        _ repository: Repository
    ) async -> [CoordinatorMessage] {
        if let file = sessionFile(for: repository) {
            do {
                let text = try String(contentsOf: file, encoding: .utf8)
                return CoordinatorTranscriptMapper.messages(from: text)
            } catch {
                logger.error(
                    "Session unreadable: \(error.localizedDescription)"
                )
            }
        }
        return await captured(repository)
    }

    /// Fallback: the terminal's text, when there is no session file yet.
    private func captured(
        _ repository: Repository
    ) async -> [CoordinatorMessage] {
        let name = Self.sessionName(for: repository)
        do {
            let output = try await rex(
                ["capture", "-s", name, "--trim"],
                directory: nil
            )
            guard output.status == 0, !output.stdout.isEmpty else {
                return []
            }
            return [
                CoordinatorMessage(
                    id: "capture",
                    author: .coordinator,
                    text: output.stdout,
                    date: nil
                )
            ]
        } catch {
            return []
        }
    }

    private func sessionFile(for repository: Repository) -> URL? {
        guard let clone = clones[repository.id] else { return nil }
        let folder = claudeProjects.appending(
            path: Self.projectFolder(for: clone),
            directoryHint: .isDirectory
        )
        if let id = sessionIDs[repository.id] {
            let file = folder.appending(path: "\(id.uuidString.lowercased()).jsonl")
            return FileManager.default.fileExists(atPath: file.path)
                ? file : nil
        }
        // shortcut: after an app restart the id is unknown, so take the
        // newest session file; upgrade when sessions are stored on disk.
        do {
            let files = try FileManager.default.contentsOfDirectory(
                at: folder,
                includingPropertiesForKeys: [.contentModificationDateKey]
            ).filter { $0.pathExtension == "jsonl" }
            return files.max { lhs, rhs in
                modified(lhs) < modified(rhs)
            }
        } catch {
            return nil // No folder yet.
        }
    }

    private func modified(_ url: URL) -> Date {
        do {
            return try url.resourceValues(
                forKeys: [.contentModificationDateKey]
            ).contentModificationDate ?? .distantPast
        } catch {
            return .distantPast
        }
    }
}
