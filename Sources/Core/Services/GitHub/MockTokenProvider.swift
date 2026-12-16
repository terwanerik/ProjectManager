public actor MockTokenProvider: TokenProvider {
    public var token: String
    public var error: GitHubError?
    public private(set) var calls: [String] = []

    public init(token: String = "mock-token") {
        self.token = token
    }

    public func setToken(_ token: String) {
        self.token = token
    }

    public func setError(_ error: GitHubError?) {
        self.error = error
    }

    public func token() async throws(GitHubError) -> String {
        calls.append("token")
        if let error { throw error }
        return token
    }
}
