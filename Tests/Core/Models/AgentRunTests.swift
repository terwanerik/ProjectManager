import Foundation
import Testing
@testable import ProjectManager

struct AgentRunTests {
    @Test func runSavedWithoutStopFieldsDecodes() throws {
        var run = PipelineFixtures.run(.code, .stopped)
        run.stopReason = .user
        run.resumedAt = PipelineFixtures.now
        let data = try JSONEncoder().encode(run)
        var json = try #require(
            JSONSerialization.jsonObject(with: data) as? [String: Any]
        )
        #expect(json.removeValue(forKey: "stopReason") != nil)
        #expect(json.removeValue(forKey: "resumedAt") != nil)
        let old = try JSONSerialization.data(withJSONObject: json)
        let decoded = try JSONDecoder().decode(AgentRun.self, from: old)
        #expect(decoded.id == run.id)
        #expect(decoded.stopReason == nil)
        #expect(decoded.resumedAt == nil)
    }
}
