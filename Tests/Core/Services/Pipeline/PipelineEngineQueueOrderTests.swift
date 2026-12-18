import Foundation
import Testing
@testable import ProjectManager

struct PipelineEngineQueueOrderTests {
    private typealias F = PipelineFixtures

    private func startedIssue(queueOrder: [Int]?) -> Int? {
        var settings = RepositorySettings.defaults(for: F.repository.id)
        settings.queueOrder = queueOrder
        let snapshot = F.snapshot(
            issues: [
                F.issue(1, status: .todo, labels: ["ready"]),
                F.issue(2, status: .todo, labels: ["ready"])
            ],
            settings: settings
        )
        for case .startAgent(.code, let issue, _) in F.actions(snapshot) {
            return issue
        }
        return nil
    }

    @Test func queueOrderDecidesWhichTodoCodeStarts() {
        #expect(startedIssue(queueOrder: [2, 1]) == 2)
        #expect(startedIssue(queueOrder: [1, 2]) == 1)
    }

    @Test func withoutAnOrderTheOldestStarts() {
        #expect(startedIssue(queueOrder: nil) == 1)
    }
}
