public actor MockUsageService: UsageService {
    public var usage: ClaudeUsage?
    public var error: UsageError?
    public private(set) var fetchCount = 0

    public init(usage: ClaudeUsage? = nil, error: UsageError? = nil) {
        self.usage = usage
        self.error = error
    }

    public func setUsage(_ usage: ClaudeUsage?) {
        self.usage = usage
    }

    public func setError(_ error: UsageError?) {
        self.error = error
    }

    public func fetch() async throws(UsageError) -> ClaudeUsage {
        fetchCount += 1
        if let error { throw error }
        guard let usage else { throw .unavailable }
        return usage
    }
}
