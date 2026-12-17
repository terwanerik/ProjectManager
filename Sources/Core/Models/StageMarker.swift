import Foundation

/// Reads the `PM-STAGE: <role> <word>` lines the Code agent prints while
/// its Build and Test subagents work.
nonisolated public enum StageMarker {
    /// The state from the last matching line, or nil without one.
    public static func state(
        for role: AgentRole,
        in entries: [LogEntry]
    ) -> StageState? {
        let prefix = "PM-STAGE: \(role.rawValue) "
        var found: StageState?
        for entry in entries {
            for line in entry.text.split(whereSeparator: \.isNewline) {
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                guard trimmed.hasPrefix(prefix) else { continue }
                switch trimmed.dropFirst(prefix.count) {
                case "running": found = .running
                case "passed": found = .done
                case "failed": found = .failed
                default: break
                }
            }
        }
        return found
    }
}
