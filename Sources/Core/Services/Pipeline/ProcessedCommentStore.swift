import Foundation
import OSLog

/// Remembers which comments the pipeline has seen and which merged pull
/// requests it cleaned up after (`processed.json`).
public actor ProcessedCommentStore {
    private let url: URL
    private let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "App",
        category: "ProcessedCommentStore"
    )

    public init(url: URL) {
        self.url = url
    }

    /// What the file holds. `seededRepositories` is nil for files written
    /// before it existed.
    public struct Stored: Sendable, Hashable {
        public let comments: Set<Int>
        public let seededRepositories: Set<String>?

        /// Cleaned up pull requests, as "owner/name#5".
        public let cleaned: Set<String>

        public init(
            comments: Set<Int>,
            seededRepositories: Set<String>?,
            cleaned: Set<String> = []
        ) {
            self.comments = comments
            self.seededRepositories = seededRepositories
            self.cleaned = cleaned
        }
    }

    private struct File: Codable {
        let processed: [Int]
        let seeded: [String]?
        let cleaned: [String]?
    }

    public func load() -> ProcessedLoad {
        guard FileManager.default.fileExists(atPath: url.path) else {
            return .missing
        }
        do {
            let data = try Data(contentsOf: url)
            let decoder = JSONDecoder()
            do {
                let file = try decoder.decode(File.self, from: data)
                return .loaded(
                    Stored(
                        comments: Set(file.processed),
                        seededRepositories: file.seeded.map(Set.init),
                        cleaned: Set(file.cleaned ?? [])
                    )
                )
            } catch {
                logger.debug("Not the current format, reading the old one")
            }
            // The first format was a bare array of ids.
            let ids = try decoder.decode([Int].self, from: data)
            return .loaded(
                Stored(comments: Set(ids), seededRepositories: nil)
            )
        } catch {
            logger.error("Load failed: \(error.localizedDescription)")
            return .unreadable(
                backup: UnreadableFile.moveAside(url, now: Date())
            )
        }
    }

    public func save(
        _ ids: Set<Int>,
        seededRepositories: Set<String>,
        cleaned: Set<String> = []
    ) {
        do {
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            let file = File(
                processed: ids.sorted(),
                seeded: seededRepositories.sorted(),
                cleaned: cleaned.sorted()
            )
            try JSONEncoder().encode(file).write(to: url, options: .atomic)
        } catch {
            logger.error("Save failed: \(error.localizedDescription)")
        }
    }
}
