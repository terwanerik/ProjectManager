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

    private func json(_ run: AgentRun) throws -> [String: Any] {
        let data = try JSONEncoder().encode(run)
        return try #require(
            JSONSerialization.jsonObject(with: data) as? [String: Any]
        )
    }

    private func decode(_ json: [String: Any]) throws -> AgentRun {
        try JSONDecoder().decode(
            AgentRun.self,
            from: JSONSerialization.data(withJSONObject: json)
        )
    }

    @Test func runWithoutTaskDecodes() throws {
        var object = try json(PipelineFixtures.run(.code, .failed))
        object.removeValue(forKey: "task")
        #expect(try decode(object).task == nil)
    }

    @Test func runWithUnknownTaskDecodes() throws {
        var object = try json(PipelineFixtures.run(.code, .failed))
        object["task"] = ["futureTask": [String: Int]()]
        let decoded = try decode(object)
        #expect(decoded.task == nil)
        #expect(decoded.role == .code)
    }

    @Test func taskSurvivesARoundTrip() throws {
        let run = PipelineFixtures.run(
            .code,
            .running,
            task: .code(brief: "Fix", commentID: 7)
        )
        #expect(try decode(json(run)) == run)
    }

    @Test func runWithoutEffortDecodes() throws {
        var run = PipelineFixtures.run(.code, .failed)
        run.effort = .high
        var object = try json(run)
        #expect(object.removeValue(forKey: "effort") != nil)
        #expect(try decode(object).effort == nil)
    }

    @Test func effortSurvivesARoundTrip() throws {
        var run = PipelineFixtures.run(.code, .running)
        run.effort = .max
        #expect(try decode(json(run)).effort == .max)
    }
}
