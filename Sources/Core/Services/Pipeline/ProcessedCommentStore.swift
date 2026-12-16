import Foundation
import OSLog

/// Remembers which comments the pipeline has seen (`processed.json`).
public actor ProcessedCommentStore {
    private let url: URL
    private let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "App",
        category: "ProcessedCommentStore"
    )

    public init(url: URL) {
        self.url = url
    }

    /// Nil when the file does not exist yet (first launch).
    public func load() -> Set<Int>? {
        guard FileManager.default.fileExists(atPath: url.path) else {
            return nil
        }
        do {
            let data = try Data(contentsOf: url)
            return Set(try JSONDecoder().decode([Int].self, from: data))
        } catch {
            logger.error("Load failed: \(error.localizedDescription)")
            return nil
        }
    }

    public func save(_ ids: Set<Int>) {
        do {
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try JSONEncoder().encode(ids.sorted()).write(
                to: url,
                options: .atomic
            )
        } catch {
            logger.error("Save failed: \(error.localizedDescription)")
        }
    }
}
