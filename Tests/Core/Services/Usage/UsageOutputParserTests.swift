import Foundation
import Testing
@testable import ProjectManager

struct UsageOutputParserTests {
    private static let zone = TimeZone(identifier: "Europe/Amsterdam")!

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = Self.zone
        return calendar
    }

    private func date(
        _ month: Int,
        _ day: Int,
        _ hour: Int,
        _ minute: Int = 0
    ) -> Date {
        calendar.date(
            from: DateComponents(
                year: 2026,
                month: month,
                day: day,
                hour: hour,
                minute: minute
            )
        )!
    }

    private var now: Date { date(12, 23, 14) }

    private let text = """
        Current session: 23% used · 58m of 5h · \
        resets Dec 23 at 3:40pm (Europe/Amsterdam)
        Current week (all models): 13% used · day 5 of 7 · \
        resets Dec 25 at 1pm (Europe/Amsterdam)
        """

    private func streamJSON(_ text: String) throws -> String {
        let object: [String: Any] = [
            "type": "result",
            "subtype": "success",
            "result": text,
            "total_cost_usd": 0
        ]
        let data = try JSONSerialization.data(withJSONObject: object)
        return "{\"type\":\"system\"}\n"
            + String(decoding: data, as: UTF8.self)
    }

    @Test
    func parsesBareText() throws {
        let usage = try UsageOutputParser.parse(
            text,
            now: now,
            calendar: calendar
        )
        #expect(usage.session.percent == 23)
        #expect(usage.session.resetsAt == date(12, 23, 15, 40))
        #expect(usage.week?.percent == 13)
        #expect(usage.week?.resetsAt == date(12, 25, 13))
    }

    @Test
    func parsesStreamJSONResultLine() throws {
        let usage = try UsageOutputParser.parse(
            try streamJSON(text),
            now: now,
            calendar: calendar
        )
        #expect(usage.session.percent == 23)
        #expect(usage.session.resetsAt == date(12, 23, 15, 40))
        #expect(usage.week?.percent == 13)
        #expect(usage.week?.resetsAt == date(12, 25, 13))
    }

    @Test
    func keepsPercentWithoutResetDates() throws {
        let usage = try UsageOutputParser.parse(
            "Current session: 40% used\nCurrent week (all models): 7% used",
            now: now,
            calendar: calendar
        )
        #expect(usage.session == UsageWindow(percent: 40, resetsAt: nil))
        #expect(usage.week == UsageWindow(percent: 7, resetsAt: nil))
    }

    @Test
    func missingWeekLineGivesNilWeek() throws {
        let usage = try UsageOutputParser.parse(
            "Current session: 5% used · resets 6pm (Europe/Amsterdam)",
            now: now,
            calendar: calendar
        )
        #expect(usage.session.percent == 5)
        #expect(usage.session.resetsAt == date(12, 23, 18))
        #expect(usage.week == nil)
    }

    @Test
    func timeWithoutDateRollsToTomorrow() throws {
        let usage = try UsageOutputParser.parse(
            "Current session: 5% used · resets 1pm (Europe/Amsterdam)",
            now: now,
            calendar: calendar
        )
        #expect(usage.session.resetsAt == date(12, 24, 13))
    }

    @Test
    func clampsPercent() throws {
        let usage = try UsageOutputParser.parse(
            "Current session: 140% used",
            now: now,
            calendar: calendar
        )
        #expect(usage.session.percent == 100)
    }

    @Test
    func unavailableForSubscriptionMessage() throws {
        let output = "/usage is only available for subscription plans"
        #expect(throws: UsageError.unavailable) {
            try UsageOutputParser.parse(output, now: now, calendar: calendar)
        }
        #expect(throws: UsageError.unavailable) {
            try UsageOutputParser.parse(
                try streamJSON("You are using an API key."),
                now: now,
                calendar: calendar
            )
        }
    }

    @Test
    func garbageIsUnreadable() throws {
        #expect(throws: UsageError.unreadable("nonsense")) {
            try UsageOutputParser.parse(
                "nonsense",
                now: now,
                calendar: calendar
            )
        }
    }
}
