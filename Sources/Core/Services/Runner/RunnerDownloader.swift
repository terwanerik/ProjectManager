import Foundation

/// Downloads one file; the seam that keeps tests off the network.
nonisolated public protocol RunnerDownloader: Sendable {
    func download(_ url: URL, to destination: URL) async throws(RunnerError)
}

nonisolated public struct URLSessionRunnerDownloader: RunnerDownloader {
    public init() {}

    @concurrent
    public func download(
        _ url: URL,
        to destination: URL
    ) async throws(RunnerError) {
        do {
            let (temporary, response) = try await URLSession.shared.download(
                from: url
            )
            if let http = response as? HTTPURLResponse,
                !(200..<300).contains(http.statusCode)
            {
                throw RunnerError.downloadFailed("status \(http.statusCode)")
            }
            if FileManager.default.fileExists(atPath: destination.path) {
                try FileManager.default.removeItem(at: destination)
            }
            try FileManager.default.moveItem(at: temporary, to: destination)
        } catch let error as RunnerError {
            throw error
        } catch {
            throw .downloadFailed(error.localizedDescription)
        }
    }
}
