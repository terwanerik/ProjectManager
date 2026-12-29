import Foundation
import Testing
@testable import ProjectManager

struct SessionLogParserTests {
    private func assistant(_ blocks: String) -> String {
        "{\"type\":\"assistant\",\"message\":{\"content\":[\(blocks)]}}"
    }

    private func text(_ value: String) -> String {
        "{\"type\":\"text\",\"text\":\"\(value)\"}"
    }

    @Test func entryIsTruncatedButFullTextIsAvailable() {
        let long = String(repeating: "a", count: 1_000)
        let line = assistant(text(long))
        let entries = SessionLogParser.entries(from: line, index: 0)
        #expect(entries.count == 1)
        #expect(entries[0].text.count == 301)
        #expect(entries[0].text.hasSuffix("…"))
        #expect(SessionLogParser.lastAssistantText(in: [line]) == long)
    }

    @Test func picksTheLastAssistantTextSkippingLaterNonText() {
        let lines = [
            assistant(text("first")),
            assistant(text("one") + "," + text("second")),
            assistant("{\"type\":\"tool_use\",\"name\":\"Bash\",\"input\":{}}"),
            "{\"type\":\"user\",\"message\":{\"content\":\"hi\"}}"
        ]
        #expect(SessionLogParser.lastAssistantText(in: lines) == "second")
    }

    @Test func noAssistantTextGivesNil() {
        let lines = ["{\"type\":\"user\",\"message\":{\"content\":\"hi\"}}"]
        #expect(SessionLogParser.lastAssistantText(in: lines) == nil)
        #expect(SessionLogParser.lastAssistantText(in: []) == nil)
    }
}
