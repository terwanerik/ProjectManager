import Foundation

public actor MockLocalRepositoryService: LocalRepositoryService {
    public var result: LocalRepository?
    public var error: LocalRepositoryError?
    public var detected: VerifyCommands?
    public var detectError: LocalRepositoryError?
    public private(set) var calls: [URL] = []

    public init(
        result: LocalRepository? = nil,
        error: LocalRepositoryError? = nil
    ) {
        self.result = result
        self.error = error
    }

    public func setResult(_ result: LocalRepository?) {
        self.result = result
    }

    public func setError(_ error: LocalRepositoryError?) {
        self.error = error
    }

    public func inspect(
        _ folder: URL
    ) async throws(LocalRepositoryError) -> LocalRepository {
        calls.append(folder)
        if let error { throw error }
        return result ?? LocalRepository(root: folder, gitHubID: "o/r")
    }

    public func setDetected(_ detected: VerifyCommands?) {
        self.detected = detected
    }

    public func setDetectError(_ error: LocalRepositoryError?) {
        detectError = error
    }

    public func detectCommands(
        in folder: URL
    ) async throws(LocalRepositoryError) -> VerifyCommands {
        calls.append(folder)
        if let detectError { throw detectError }
        return detected ?? VerifyCommands(
            build: "swift build",
            test: "swift test"
        )
    }
}
