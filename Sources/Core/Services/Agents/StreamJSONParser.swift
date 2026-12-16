import Foundation

/// Parses the stdout lines of `claude -p --output-format stream-json`.
nonisolated public struct StreamJSONParser: Sendable {
    nonisolated public struct Line: Sendable, Equatable {
        public var entries: [LogEntry]
        public var sessionID: UUID?
        public var result: Summary?

        public init(
            entries: [LogEntry] = [],
            sessionID: UUID? = nil,
            result: Summary? = nil
        ) {
            self.entries = entries
            self.sessionID = sessionID
            self.result = result
        }
    }

    nonisolated public struct Summary: Sendable, Equatable {
        public let text: String
        public let costUSD: Double?
        public let isError: Bool

        public init(text: String, costUSD: Double?, isError: Bool) {
            self.text = text
            self.costUSD = costUSD
            self.isError = isError
        }
    }

    private var index = 0

    public init() {}

    /// Lines without a timestamp are dated `now`.
    public mutating func parse(_ line: String, now: Date = Date()) -> Line {
        defer { index += 1 }
        guard
            let object = SessionLogParser.jsonObject(line),
            let type = object["type"] as? String
        else { return Line() }
        switch type {
        case "assistant", "user":
            let entries = SessionLogParser.entries(from: line, index: index)
            return Line(entries: entries.map { Self.dated($0, now) })
        case "system":
            let id = (object["session_id"] as? String).flatMap(UUID.init)
            return Line(sessionID: id)
        case "result":
            let text = object["result"] as? String ?? ""
            let cost = object["total_cost_usd"] as? Double
            let isError = object["is_error"] as? Bool ?? false
            var summary = isError
                ? String(
                    localized: "Agents.Log.Failed",
                    defaultValue: "Failed"
                )
                : String(
                    localized: "Agents.Log.Finished",
                    defaultValue: "Finished"
                )
            if let cost { summary += String(format: " · $%.2f", cost) }
            let entry = LogEntry(
                id: index * SessionLogParser.blockStride,
                date: now,
                kind: isError ? .error : .system,
                text: summary
            )
            return Line(
                entries: [entry],
                result: Summary(text: text, costUSD: cost, isError: isError)
            )
        default:
            return Line()
        }
    }

    private static func dated(
        _ entry: LogEntry,
        _ fallback: Date
    ) -> LogEntry {
        LogEntry(
            id: entry.id,
            date: entry.date ?? fallback,
            kind: entry.kind,
            text: entry.text
        )
    }
}
