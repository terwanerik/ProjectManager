nonisolated public enum QuestionKind: Sendable, Hashable, Codable {
    case answer
    case approval(prNumber: Int, sha: String)
}
