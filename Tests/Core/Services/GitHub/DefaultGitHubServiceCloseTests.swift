import Foundation
import Testing
@testable import ProjectManager

struct DefaultGitHubServiceCloseTests {
    private let repo = Repository(
        id: "o/r",
        owner: "o",
        name: "r",
        isPrivate: false,
        defaultBranch: "main"
    )

    @Test(arguments: [
        (IssueCloseReason.completed, "completed"),
        (IssueCloseReason.notPlanned, "not_planned")
    ])
    func closeIssueSendsAPatchWithTheReason(
        reason: IssueCloseReason,
        expected: String
    ) async throws {
        let http = MockHTTPClient { _ in MockHTTPClient.response(200) }
        let service = DefaultGitHubService(
            tokens: MockTokenProvider(token: "tok-123"),
            http: http
        )
        try await service.closeIssue(7, reason: reason, in: repo)
        let request = try #require(await http.requests.first)
        #expect(request.httpMethod == "PATCH")
        #expect(request.url?.path == "/repos/o/r/issues/7")
        let sent = try #require(request.httpBody)
        let object = try JSONSerialization.jsonObject(with: sent)
        #expect(
            (object as? [String: String])
                == ["state": "closed", "state_reason": expected]
        )
    }

    @Test func updatePullRequestBaseSendsAPatchWithTheBase() async throws {
        let http = MockHTTPClient { _ in MockHTTPClient.response(200) }
        let service = DefaultGitHubService(
            tokens: MockTokenProvider(token: "tok-123"),
            http: http
        )
        try await service.updatePullRequestBase(11, base: "main", in: repo)
        let request = try #require(await http.requests.first)
        #expect(request.httpMethod == "PATCH")
        #expect(request.url?.path == "/repos/o/r/pulls/11")
        let sent = try #require(request.httpBody)
        let object = try JSONSerialization.jsonObject(with: sent)
        #expect((object as? [String: String]) == ["base": "main"])
    }
}
