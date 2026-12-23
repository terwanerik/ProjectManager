import Foundation

nonisolated public enum UsageOutputParser {
    public static func parse(
        _ output: String,
        now: Date = .now,
        calendar: Calendar = .current
    ) throws(UsageError) -> ClaudeUsage {
        let text = resultText(in: output)
        let lines = text.split(whereSeparator: \.isNewline)
            .map { String($0.drop { !$0.isLetter }) }
        let sessionLine = lines.first {
            $0.lowercased().hasPrefix("current session")
                && percent(in: $0) != nil
        }
        let weekLines = lines.filter {
            $0.lowercased().hasPrefix("current week")
                && percent(in: $0) != nil
        }
        let weekLine = weekLines.first {
            $0.lowercased().contains("all models")
        } ?? weekLines.first
        guard let sessionLine else {
            let lowered = text.lowercased()
            let isAPIKey = lowered.contains("api")
                && lowered.contains("key")
            if isAPIKey || lowered.contains("subscription") {
                throw .unavailable
            }
            throw .unreadable(String(text.prefix(200)))
        }
        return ClaudeUsage(
            session: window(sessionLine, now: now, calendar: calendar),
            week: weekLine.map {
                window($0, now: now, calendar: calendar)
            }
        )
    }

    // MARK: - Extraction

    private static func resultText(in output: String) -> String {
        var result: String?
        for line in output.split(whereSeparator: \.isNewline) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard trimmed.hasPrefix("{"),
                  let data = trimmed.data(using: .utf8),
                  let object = jsonObject(data),
                  let dictionary = object as? [String: Any],
                  dictionary["type"] as? String == "result",
                  let text = dictionary["result"] as? String
            else { continue }
            result = text
        }
        return result ?? output
    }

    private static func jsonObject(_ data: Data) -> Any? {
        do {
            return try JSONSerialization.jsonObject(with: data)
        } catch {
            return nil
        }
    }

    private static func percent(in line: String) -> Int? {
        guard let match = firstMatch(#"(\d+)\s*%"#, in: line),
              let value = Int(match[1] ?? "")
        else { return nil }
        return min(max(value, 0), 100)
    }

    private static func window(
        _ line: String,
        now: Date,
        calendar: Calendar
    ) -> UsageWindow {
        UsageWindow(
            percent: percent(in: line) ?? 0,
            resetsAt: reset(in: line, now: now, calendar: calendar)
        )
    }

    // MARK: - Reset

    private static let months = [
        "jan", "feb", "mar", "apr", "may", "jun",
        "jul", "aug", "sep", "oct", "nov", "dec"
    ]

    private static func reset(
        in line: String,
        now: Date,
        calendar: Calendar
    ) -> Date? {
        let pattern = #"resets\s+(?:([A-Za-z]{3,9})\.?\s+(\d{1,2})"#
            + #"(?:,?\s+(\d{4}))?,?\s+)?(?:at\s+)?(\d{1,2})"#
            + #"(?::(\d{2}))?\s*(am|pm)(?:\s*\(([^)]+)\))?"#
        guard let match = firstMatch(pattern, in: line),
              var hour = Int(match[4] ?? ""),
              let meridiem = match[6]?.lowercased(),
              (1...12).contains(hour)
        else { return nil }
        let minute = Int(match[5] ?? "0") ?? 0
        guard (0..<60).contains(minute) else { return nil }
        hour = hour % 12 + (meridiem == "pm" ? 12 : 0)

        var calendar = calendar
        if let identifier = match[7],
           let zone = TimeZone(identifier: identifier) {
            calendar.timeZone = zone
        }

        if let monthName = match[1], let dayText = match[2] {
            guard let month = months.firstIndex(
                of: String(monthName.lowercased().prefix(3))
            ), let day = Int(dayText)
            else { return nil }
            if let yearText = match[3], let year = Int(yearText) {
                return date(year, month + 1, day, hour, minute, calendar)
            }
            let year = calendar.component(.year, from: now)
            let cutoff = now.addingTimeInterval(-86_400)
            guard let candidate = date(
                year, month + 1, day, hour, minute, calendar
            ) else { return nil }
            if candidate >= cutoff { return candidate }
            return date(year + 1, month + 1, day, hour, minute, calendar)
        }

        var parts = calendar.dateComponents([.year, .month, .day], from: now)
        parts.hour = hour
        parts.minute = minute
        parts.second = 0
        guard let today = calendar.date(from: parts) else { return nil }
        if today > now { return today }
        return calendar.date(byAdding: .day, value: 1, to: today)
    }

    private static func date(
        _ year: Int,
        _ month: Int,
        _ day: Int,
        _ hour: Int,
        _ minute: Int,
        _ calendar: Calendar
    ) -> Date? {
        let parts = DateComponents(
            year: year,
            month: month,
            day: day,
            hour: hour,
            minute: minute,
            second: 0
        )
        return calendar.date(from: parts)
    }

    // MARK: - Regex

    /// Capture groups by index; index 0 is the whole match.
    private static func firstMatch(
        _ pattern: String,
        in text: String
    ) -> [Int: String]? {
        let regex: NSRegularExpression
        do {
            regex = try NSRegularExpression(
                pattern: pattern,
                options: [.caseInsensitive]
            )
        } catch {
            assertionFailure("Invalid pattern \(pattern)")
            return nil
        }
        let range = NSRange(text.startIndex..., in: text)
        guard let match = regex.firstMatch(in: text, range: range)
        else { return nil }
        var groups: [Int: String] = [:]
        for index in 0..<match.numberOfRanges {
            guard let groupRange = Range(
                match.range(at: index),
                in: text
            ) else { continue }
            groups[index] = String(text[groupRange])
        }
        return groups
    }
}
