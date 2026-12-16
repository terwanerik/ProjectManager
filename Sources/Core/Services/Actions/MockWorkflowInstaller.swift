import Foundation

public actor MockWorkflowInstaller: WorkflowInstaller {
    public var url = URL(string: "https://github.com/o/r/pull/1")!
    public var error: GitHubError?
    public private(set) var installed: [[String: String]] = []

    public init() {}

    public func setError(_ error: GitHubError?) { self.error = error }

    public func install(
        _ files: [String: String],
        in repository: Repository
    ) async throws(GitHubError) -> URL {
        installed.append(files)
        if let error { throw error }
        return url
    }
}
