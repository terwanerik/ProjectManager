nonisolated public struct IssuePage: Sendable, Hashable, Codable {
    /// Nil means not modified (the etag still matches).
    public let issues: [Issue]?
    public let etag: String?
    public let rateLimit: RateLimit

    public init(
        issues: [Issue]?,
        etag: String?,
        rateLimit: RateLimit
    ) {
        self.issues = issues
        self.etag = etag
        self.rateLimit = rateLimit
    }
}
