import Foundation

/// Reads the `PM-REPLY <id>: <text>` lines that end a PR feedback run.
nonisolated public enum ReviewReplyParser {
    private static let prefix = "PM-REPLY "

    /// Reply text per comment id. A reply runs until the next `PM-REPLY`
    /// line or the end. Lines with a malformed id are skipped.
    public static func replies(in text: String) -> [Int: String] {
        var result: [Int: String] = [:]
        var current: Int?
        var buffer: [String] = []
        func flush() {
            if let current {
                result[current] = buffer.joined(separator: "\n")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
            }
            buffer = []
        }
        for line in text.split(
            separator: "\n",
            omittingEmptySubsequences: false
        ).map(String.init) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard trimmed.hasPrefix(prefix) else {
                buffer.append(line)
                continue
            }
            flush()
            let rest = trimmed.dropFirst(prefix.count)
            guard
                let colon = rest.firstIndex(of: ":"),
                let id = Int(
                    rest[..<colon].trimmingCharacters(in: .whitespaces)
                )
            else {
                current = nil
                continue
            }
            current = id
            buffer = [String(rest[rest.index(after: colon)...])]
        }
        flush()
        return result
    }
}
