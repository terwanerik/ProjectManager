import Foundation
import Testing
@testable import ProjectManager

struct TodoQueueTests {
    private func issue(
        _ number: Int,
        age: TimeInterval = 0
    ) -> ProjectManager.Issue {
        ProjectManager.Issue(
            number: number,
            nodeID: "n\(number)",
            repositoryID: "o/r",
            title: "T",
            body: "",
            author: "me",
            status: .todo,
            labels: [],
            assignees: [],
            updatedAt: Date(timeIntervalSince1970: 1_000_000 - age)
        )
    }

    @Test func listedNumbersComeFirstInOrder() {
        let issues = [issue(1), issue(2), issue(3)]
        let result = TodoQueue.ordered(issues, by: [3, 1])
        #expect(result.map(\.number) == [3, 1, 2])
    }

    @Test func theRestComeOldestFirst() {
        let issues = [issue(1, age: 10), issue(2, age: 30), issue(3, age: 20)]
        let result = TodoQueue.ordered(issues, by: [])
        #expect(result.map(\.number) == [2, 3, 1])
    }

    @Test func staleNumbersAreIgnored() {
        let issues = [issue(1), issue(2)]
        let result = TodoQueue.ordered(issues, by: [9, 2, 8])
        #expect(result.map(\.number) == [2, 1])
    }
}
