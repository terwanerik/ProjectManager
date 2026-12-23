import Foundation
import Testing
@testable import ProjectManager

struct ClaudeUsageTests {
    private let early = Date(timeIntervalSince1970: 1_000)
    private let late = Date(timeIntervalSince1970: 2_000)

    @Test func highestPercentIsTheLargerWindow() {
        let usage = ClaudeUsage(
            session: UsageWindow(percent: 30),
            week: UsageWindow(percent: 70)
        )
        #expect(usage.highestPercent == 70)
    }

    @Test func highestPercentWithoutAWeekIsTheSession() {
        let usage = ClaudeUsage(session: UsageWindow(percent: 42))
        #expect(usage.highestPercent == 42)
    }

    @Test func earliestResetIsTheSoonerDate() {
        let usage = ClaudeUsage(
            session: UsageWindow(percent: 1, resetsAt: late),
            week: UsageWindow(percent: 1, resetsAt: early)
        )
        #expect(usage.earliestReset == early)
    }

    @Test func earliestResetSkipsMissingDates() {
        let usage = ClaudeUsage(
            session: UsageWindow(percent: 1),
            week: UsageWindow(percent: 1, resetsAt: late)
        )
        #expect(usage.earliestReset == late)
    }

    @Test func earliestResetIsNilWithoutAnyDate() {
        let usage = ClaudeUsage(session: UsageWindow(percent: 1))
        #expect(usage.earliestReset == nil)
    }
}
