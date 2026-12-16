import Foundation

public actor MockRunnerDownloader: RunnerDownloader {
    public var error: RunnerError?
    public private(set) var downloads: [URL] = []

    public init(error: RunnerError? = nil) {
        self.error = error
    }

    public func setError(_ error: RunnerError?) { self.error = error }

    public func download(
        _ url: URL,
        to destination: URL
    ) async throws(RunnerError) {
        downloads.append(url)
        if let error { throw error }
        // The service reuses the file it finds at the destination.
        do {
            try FileManager.default.createDirectory(
                at: destination.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try Data().write(to: destination)
        } catch {
            throw .downloadFailed(error.localizedDescription)
        }
    }
}
