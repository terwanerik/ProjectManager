import Foundation
import Testing
@testable import ProjectManager

struct ProcessSummaryTests {
    @Test func shortensLongArgumentsAndNewlines() {
        let summary = DefaultProcessRunner.summary(
            executable: URL(filePath: "/opt/homebrew/bin/claude"),
            arguments: [
                "--bg",
                "line one\nline two " + String(repeating: "a", count: 80),
                "--model",
                "opus"
            ]
        )
        #expect(summary.hasPrefix("claude --bg line one⏎line two "))
        #expect(summary.contains("…("))
        #expect(summary.contains(" chars)"))
        #expect(summary.hasSuffix("--model opus"))
    }

    @Test func keepsShortArguments() {
        let summary = DefaultProcessRunner.summary(
            executable: URL(filePath: "/usr/bin/git"),
            arguments: ["status", "--short"]
        )
        #expect(summary == "git status --short")
    }
}
