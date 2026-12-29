import Foundation

/// Turns one line of a Claude session file (also the shape of the
/// `assistant` and `user` lines in stream-json) into log entries.
/// A line can hold several blocks, so entry ids are
/// `lineIndex * blockStride + blockIndex`.
nonisolated public enum SessionLogParser {
    public static let blockStride = 100
    private static let textLimit = 300

    public static func entries(from line: String, index: Int) -> [LogEntry] {
        guard
            let object = jsonObject(line),
            let type = object["type"] as? String,
            type == "assistant" || type == "user",
            let message = object["message"] as? [String: Any]
        else { return [] }
        let date = (object["timestamp"] as? String).flatMap(parseDate)
        var texts: [(LogKind, String)] = []
        if let text = message["content"] as? String {
            texts.append((.user, text))
        } else if let blocks = message["content"] as? [[String: Any]] {
            for block in blocks {
                texts += entry(for: block, isUser: type == "user")
            }
        }
        return texts.enumerated().compactMap { offset, item in
            let text = item.1.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { return nil }
            return LogEntry(
                id: index * blockStride + offset,
                date: date,
                kind: item.0,
                text: text
            )
        }
    }

    /// The last non-empty `text` block of the last `assistant` line, in full
    /// (no truncation), or nil when there is none.
    public static func lastAssistantText(in lines: [String]) -> String? {
        for line in lines.reversed() {
            guard
                let object = jsonObject(line),
                object["type"] as? String == "assistant",
                let message = object["message"] as? [String: Any],
                let blocks = message["content"] as? [[String: Any]]
            else { continue }
            let texts = blocks.compactMap { block -> String? in
                guard block["type"] as? String == "text",
                      let text = block["text"] as? String
                else { return nil }
                let trimmed = text.trimmingCharacters(
                    in: .whitespacesAndNewlines
                )
                return trimmed.isEmpty ? nil : trimmed
            }
            if let last = texts.last { return last }
        }
        return nil
    }

    public static func jsonObject(_ line: String) -> [String: Any]? {
        guard let data = line.data(using: .utf8) else { return nil }
        do {
            return try JSONSerialization.jsonObject(with: data)
                as? [String: Any]
        } catch {
            return nil
        }
    }

    public static func truncated(_ text: String) -> String {
        text.count > textLimit ? String(text.prefix(textLimit)) + "…" : text
    }

    private static func entry(
        for block: [String: Any],
        isUser: Bool
    ) -> [(LogKind, String)] {
        switch block["type"] as? String {
        case "text":
            guard let text = block["text"] as? String else { return [] }
            return [(isUser ? .user : .assistant, truncated(text))]
        case "tool_use":
            let name = block["name"] as? String ?? "Tool"
            let input = block["input"] as? [String: Any] ?? [:]
            return [(.tool, truncated(toolSummary(name, input)))]
        case "tool_result":
            let first = resultText(block["content"])
                .split(whereSeparator: \.isNewline).first.map(String.init)
            guard let first else { return [] }
            let failed = block["is_error"] as? Bool == true
            return [(failed ? .error : .toolResult, truncated(first))]
        default:
            return []
        }
    }

    private static func toolSummary(
        _ name: String,
        _ input: [String: Any]
    ) -> String {
        let keys = ["command", "file_path", "notebook_path", "path", "pattern",
                    "url", "description"]
        let detail = keys.lazy.compactMap { input[$0] as? String }.first
        guard let detail else { return name }
        let firstLine = detail.split(whereSeparator: \.isNewline).first
        return name + " " + (firstLine.map(String.init) ?? detail)
    }

    private static func resultText(_ content: Any?) -> String {
        if let text = content as? String { return text }
        let blocks = content as? [[String: Any]] ?? []
        return blocks.compactMap { $0["text"] as? String }
            .joined(separator: "\n")
    }

    private static func parseDate(_ text: String) -> Date? {
        for fractional in [true, false] {
            let style = Date.ISO8601FormatStyle(
                includingFractionalSeconds: fractional
            )
            do {
                return try Date(text, strategy: style)
            } catch {
                continue
            }
        }
        return nil
    }
}
