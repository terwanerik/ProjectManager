import Foundation

/// Maps a Claude session JSONL to chat messages: user and assistant text
/// only. Tool calls, tool results and meta lines are skipped.
nonisolated public enum CoordinatorTranscriptMapper {
    public static func messages(from jsonl: String) -> [CoordinatorMessage] {
        var result: [CoordinatorMessage] = []
        let lines = jsonl.split(separator: "\n")
        for (index, line) in lines.enumerated() {
            guard let message = message(from: line, index: index) else {
                continue
            }
            result.append(message)
        }
        return result
    }

    private static func message(
        from line: Substring,
        index: Int
    ) -> CoordinatorMessage? {
        let object: Any
        do {
            object = try JSONSerialization.jsonObject(
                with: Data(line.utf8)
            )
        } catch {
            return nil // A half-written last line.
        }
        guard
            let json = object as? [String: Any],
            let type = json["type"] as? String,
            let author = author(of: type),
            json["isMeta"] as? Bool != true,
            let body = json["message"] as? [String: Any]
        else { return nil }
        let text = text(of: body["content"])
        guard !text.isEmpty else { return nil }
        return CoordinatorMessage(
            id: json["uuid"] as? String ?? "line-\(index)",
            author: author,
            text: text,
            date: date(json["timestamp"] as? String)
        )
    }

    private static func author(of type: String) -> MessageAuthor? {
        switch type {
        case "user": .you
        case "assistant": .coordinator
        default: nil
        }
    }

    private static func text(of content: Any?) -> String {
        if let string = content as? String {
            return string.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        guard let blocks = content as? [[String: Any]] else { return "" }
        return blocks
            .compactMap { block in
                block["type"] as? String == "text"
                    ? block["text"] as? String : nil
            }
            .joined(separator: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func date(_ string: String?) -> Date? {
        guard let string else { return nil }
        do {
            return try Date(
                string,
                strategy: Date.ISO8601FormatStyle(
                    includingFractionalSeconds: true
                )
            )
        } catch {
            return nil
        }
    }
}
