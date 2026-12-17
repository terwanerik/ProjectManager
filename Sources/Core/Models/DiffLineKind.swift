nonisolated public enum DiffLineKind: String, Sendable, Hashable, Codable {
    case added
    case removed
    case unchanged

    public init(line: some StringProtocol) {
        if line.hasPrefix("+") {
            self = .added
        } else if line.hasPrefix("-") {
            self = .removed
        } else {
            self = .unchanged
        }
    }
}
