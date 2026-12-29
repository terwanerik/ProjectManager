import Foundation
import OSLog

/// Reads Claude's session files under `~/.claude/projects`.
public actor DefaultLogStore: LogStore {
    private let root: URL
    private let pollInterval: Duration
    private let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "App",
        category: "LogStore"
    )

    public init(
        root: URL = URL.homeDirectory
            .appending(path: ".claude/projects", directoryHint: .isDirectory),
        pollInterval: Duration = .seconds(1)
    ) {
        self.root = root
        self.pollInterval = pollInterval
    }

    /// `<root>/<worktree path, every non-alphanumeric as "-">/<session>.jsonl`.
    public static func sessionFile(
        root: URL,
        sessionID: UUID,
        worktree: URL
    ) -> URL {
        let folder = String(
            worktree.standardizedFileURL.path.map {
                $0.isASCII && ($0.isLetter || $0.isNumber) ? $0 : "-"
            }
        )
        return root
            .appending(path: folder, directoryHint: .isDirectory)
            .appending(
                path: sessionID.uuidString.lowercased() + ".jsonl",
                directoryHint: .notDirectory
            )
    }

    public func entries(sessionID: UUID, worktree: URL) async -> [LogEntry] {
        read(Self.sessionFile(
            root: root,
            sessionID: sessionID,
            worktree: worktree
        ))
    }

    public func lastAssistantText(
        sessionID: UUID,
        worktree: URL
    ) async -> String? {
        let file = Self.sessionFile(
            root: root,
            sessionID: sessionID,
            worktree: worktree
        )
        guard FileManager.default.fileExists(atPath: file.path) else {
            return nil
        }
        do {
            let text = try String(contentsOf: file, encoding: .utf8)
            return SessionLogParser.lastAssistantText(
                in: text.split(
                    separator: "\n",
                    omittingEmptySubsequences: true
                ).map(String.init)
            )
        } catch {
            logger.error("Read failed: \(error.localizedDescription)")
            return nil
        }
    }

    public func follow(
        sessionID: UUID,
        worktree: URL
    ) async -> AsyncStream<[LogEntry]> {
        let file = Self.sessionFile(
            root: root,
            sessionID: sessionID,
            worktree: worktree
        )
        let (stream, continuation) = AsyncStream<[LogEntry]>.makeStream()
        let path = file.path
        let log = logger
        let task = Task {
            log.debug("Following \(path, privacy: .public)")
            var last: [LogEntry]?
            var seen: Bool?
            while !Task.isCancelled {
                let exists = FileManager.default.fileExists(atPath: path)
                if seen == nil, !exists {
                    log.info(
                        "Session file not there yet: \(path, privacy: .public)"
                    )
                }
                if exists, seen != true {
                    log.info(
                        "Session file found: \(path, privacy: .public)"
                    )
                }
                seen = exists
                // shortcut: re-reads the whole file each poll, fine for
                // session logs of a few MB; tail by offset if they grow.
                let current = read(file)
                if current != last {
                    continuation.yield(current)
                    last = current
                }
                do {
                    try await Task.sleep(for: pollInterval)
                } catch {
                    break
                }
            }
            log.debug("Stopped following \(path, privacy: .public)")
            continuation.finish()
        }
        continuation.onTermination = { _ in task.cancel() }
        return stream
    }

    private func read(_ file: URL) -> [LogEntry] {
        guard FileManager.default.fileExists(atPath: file.path) else {
            return []
        }
        let text: String
        do {
            text = try String(contentsOf: file, encoding: .utf8)
        } catch {
            logger.error("Read failed: \(error.localizedDescription)")
            return []
        }
        return text.split(separator: "\n", omittingEmptySubsequences: false)
            .enumerated()
            .flatMap { SessionLogParser.entries(from: String($1), index: $0) }
    }
}
