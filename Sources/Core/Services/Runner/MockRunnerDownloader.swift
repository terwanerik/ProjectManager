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
    }
}
