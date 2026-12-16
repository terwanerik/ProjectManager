nonisolated public enum SetupStatus: Sendable, Hashable {
    case ok(detail: String)
    case warning(detail: String)
    case missing(detail: String)
    case notApplicable
}
