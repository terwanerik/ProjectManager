import Foundation

public actor MockLocalRepositoryService: LocalRepositoryService {
    public var result: LocalRepository?
    public var error: LocalRepositoryError?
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
}
