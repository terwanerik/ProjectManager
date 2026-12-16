import Foundation

/// Reads the runner's console output. Lines look like
/// `2026-12-16 09:43:04Z: Running job: Build`.
nonisolated public enum RunnerOutputParser {
    /// The new state a line implies, or nil when it says nothing.
    public static func state(for line: String) -> RunnerState? {
        if line.contains("Listening for Jobs") { return .idle }
        if let range = line.range(of: "Running job: ") {
            let job = line[range.upperBound...]
                .trimmingCharacters(in: .whitespaces)
            return .busy(job: job)
        }
        if line.contains("completed with result") { return .idle }
        return nil
    }
}
