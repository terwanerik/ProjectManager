import Testing
@testable import ProjectManager

@MainActor
struct IssueStatusTests {
    @Test(arguments: [
        (nil, IssueStatus.backlog),
        ("Draft", .backlog),
        ("Backlog", .backlog),
        ("Todo", .todo),
        ("In progress", .inProgress),
        ("  in REVIEW ", .inReview),
        ("Done", .done),
        ("Not planned", .notPlanned),
        ("Duplicate", .duplicate),
        ("Whatever", .backlog)
    ] as [(String?, IssueStatus)])
    func mapsGitHubName(name: String?, expected: IssueStatus) {
        #expect(IssueStatus(gitHubName: name) == expected)
    }

    @Test(arguments: IssueStatus.allCases)
    func roundTripsGitHubName(status: IssueStatus) {
        #expect(IssueStatus(gitHubName: status.gitHubName) == status)
    }

    @Test func boardColumnsAreTheFirstFive() {
        #expect(IssueStatus.boardColumns.count == 5)
        #expect(IssueStatus.boardColumns.last == .done)
    }
}
