import Foundation

/// Run records as one JSON file, written atomically.
public actor DefaultRunStore: RunStore {
    private let url: URL

    public init(url: URL) {
        self.url = url
    }

    public func load() async throws(RunStoreError) -> [AgentRun] {
        guard FileManager.default.fileExists(atPath: url.path) else {
            return []
        }
        do {
            let data = try Data(contentsOf: url)
            return try JSONDecoder().decode([AgentRun].self, from: data)
        } catch {
            throw .readFailed(error.localizedDescription)
        }
    }

    public func save(_ runs: [AgentRun]) async throws(RunStoreError) {
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try encoder.encode(runs).write(to: url, options: .atomic)
        } catch {
            throw .writeFailed(error.localizedDescription)
        }
    }
}
