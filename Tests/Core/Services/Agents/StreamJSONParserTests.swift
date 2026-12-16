import Foundation
import Testing
@testable import ProjectManager

struct StreamJSONParserTests {
    private let now = Date(timeIntervalSince1970: 1_000)

    @Test func assistantBlocksBecomeTextAndToolEntries() {
        var parser = StreamJSONParser()
        let line = """
        {"type":"assistant","message":{"content":[\
        {"type":"text","text":"Hello"},\
        {"type":"tool_use","name":"Read","input":{"file_path":"a.swift"}}]}}
        """
        let parsed = parser.parse(line, now: now)
        #expect(parsed.entries.map(\.kind) == [.assistant, .tool])
        #expect(parsed.entries.map(\.text) == ["Hello", "Read a.swift"])
        #expect(parsed.entries.allSatisfy { $0.date == now })
        #expect(Set(parsed.entries.map(\.id)).count == 2)
    }

    @Test func toolResultKeepsFirstLine() {
        var parser = StreamJSONParser()
        let line = """
        {"type":"user","message":{"content":[\
        {"type":"tool_result","content":"line one\\nline two"}]}}
        """
        let entries = parser.parse(line, now: now).entries
        #expect(entries.map(\.kind) == [.toolResult])
        #expect(entries.first?.text == "line one")
    }

    @Test func failedToolResultIsAnError() {
        var parser = StreamJSONParser()
        let line = """
        {"type":"user","message":{"content":[\
        {"type":"tool_result","is_error":true,\
        "content":[{"type":"text","text":"boom"}]}]}}
        """
        let entries = parser.parse(line, now: now).entries
        #expect(entries.map(\.kind) == [.error])
        #expect(entries.first?.text == "boom")
    }

    @Test func resultLineCarriesCost() {
        var parser = StreamJSONParser()
        let line = """
        {"type":"result","result":"All done","total_cost_usd":0.42,\
        "is_error":false}
        """
        let parsed = parser.parse(line, now: now)
        #expect(parsed.result?.text == "All done")
        #expect(parsed.result?.costUSD == 0.42)
        #expect(parsed.entries.first?.kind == .system)
        #expect(parsed.entries.first?.text.contains("0.42") == true)
    }

    @Test func initLineGivesSessionID() {
        var parser = StreamJSONParser()
        let id = UUID()
        let line = """
        {"type":"system","subtype":"init","session_id":"\(id.uuidString)"}
        """
        #expect(parser.parse(line, now: now).sessionID == id)
    }

    @Test func otherTypesAndGarbageAreIgnored() {
        var parser = StreamJSONParser()
        #expect(parser.parse(#"{"type":"rate_limit_event"}"#).entries.isEmpty)
        #expect(parser.parse("not json").entries.isEmpty)
        #expect(parser.parse("").entries.isEmpty)
    }

    @Test func sessionFileUserStringAndTimestamp() {
        let line = """
        {"type":"user","timestamp":"2026-12-16T09:41:02.123Z",\
        "message":{"role":"user","content":"Fix it"}}
        """
        let entries = SessionLogParser.entries(from: line, index: 3)
        #expect(entries.count == 1)
        #expect(entries.first?.kind == .user)
        #expect(entries.first?.date != nil)
        #expect(entries.first?.id == 3 * SessionLogParser.blockStride)
    }

    @Test func sessionFileIgnoresOtherTypes() {
        let line = #"{"type":"queue-operation","operation":"enqueue"}"#
        #expect(SessionLogParser.entries(from: line, index: 0).isEmpty)
    }
}
