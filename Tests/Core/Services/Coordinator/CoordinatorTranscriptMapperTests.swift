import Testing
@testable import ProjectManager

struct CoordinatorTranscriptMapperTests {
    @Test func mapsUserAndAssistantText() {
        let jsonl = """
        {"type":"user","uuid":"u1","timestamp":"2026-12-16T09:43:04.123Z","message":{"role":"user","content":"Hello"}}
        {"type":"assistant","uuid":"a1","message":{"content":[{"type":"thinking","thinking":"x"},{"type":"text","text":"Hi there"},{"type":"tool_use","name":"Edit"}]}}
        {"type":"user","uuid":"u2","message":{"content":[{"type":"tool_result","content":"ok"}]}}
        {"type":"summary"}
        {"type":"assistant","uuid":"a2","mess
        """
        let messages = CoordinatorTranscriptMapper.messages(from: jsonl)
        #expect(messages.map(\.id) == ["u1", "a1"])
        #expect(messages.map(\.author) == [.you, .coordinator])
        #expect(messages.map(\.text) == ["Hello", "Hi there"])
        #expect(messages[0].date != nil)
        #expect(messages[1].date == nil)
    }
}
