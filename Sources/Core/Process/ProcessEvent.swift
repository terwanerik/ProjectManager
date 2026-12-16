nonisolated public enum ProcessEvent: Sendable, Hashable {
    case line(String)
    case errorLine(String)
    case exit(Int32)
}
