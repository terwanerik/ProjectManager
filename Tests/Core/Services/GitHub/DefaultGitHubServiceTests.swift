import Foundation
import Testing
@testable import ProjectManager

struct DefaultGitHubServiceTests {
    private let repo = Repository(
        id: "o/r",
        owner: "o",
        name: "r",
        isPrivate: false,
        defaultBranch: "main"
    )

    private func service(
        _ handler: @escaping MockHTTPClient.Handler
    ) -> (DefaultGitHubService, MockHTTPClient) {
        let http = MockHTTPClient(handler: handler)
        let service = DefaultGitHubService(
            tokens: MockTokenProvider(token: "tok-123"),
            http: http
        )
        return (service, http)
    }

    private func issue(
        status: IssueStatus = .inProgress
    ) -> ProjectManager.Issue {
        ProjectManager.Issue(
            number: 7,
            nodeID: "I_7",
            repositoryID: "o/r",
            title: "t",
            body: "",
            author: "me",
            status: status,
            labels: [],
            assignees: [],
            updatedAt: Date()
        )
    }

    private nonisolated static let issuesJSON = """
    {"data":{"repository":{
      "open":{"nodes":[
        {"number":1,"id":"I_1","title":"A","body":"b","state":"OPEN",
         "author":{"login":"me"},"labels":{"nodes":[{"name":"bug"}]},
         "assignees":{"nodes":[]},"updatedAt":"2026-12-16T10:00:00Z",
         "status":{"name":"Draft"},
         "closedByPullRequestsReferences":{"nodes":[{"number":9}]}},
        {"number":2,"id":"I_2","title":"B","body":"","state":"OPEN",
         "author":null,"labels":{"nodes":[]},"assignees":{"nodes":[]},
         "updatedAt":"2026-12-16T11:00:00Z","status":{"name":"In review"},
         "closedByPullRequestsReferences":{"nodes":[]}}]},
      "closed":{"nodes":[
        {"number":3,"id":"I_3","title":"C","body":"","state":"CLOSED",
         "author":{"login":"me"},"labels":{"nodes":[]},
         "assignees":{"nodes":[]},"updatedAt":"2026-12-15T11:00:00Z",
         "status":null,"closedByPullRequestsReferences":{"nodes":[]}}]}
    }}}
    """

    private nonisolated static func issuesRouter(
        probe: Int = 200
    ) -> MockHTTPClient.Handler {
        { request throws(GitHubError) in
            if request.url?.path == "/graphql" {
                return MockHTTPClient.response(body: issuesJSON)
            }
            return MockHTTPClient.response(
                probe,
                headers: [
                    "ETag": "\"abc\"",
                    "x-ratelimit-remaining": "4999",
                    "x-ratelimit-reset": "1800000000"
                ]
            )
        }
    }

    @Test func sendsAuthAndVersionHeaders() async throws {
        let (service, http) = service { _ in
            MockHTTPClient.response(body: #"{"login":"me"}"#)
        }
        #expect(try await service.currentUser() == "me")
        let request = try #require(await http.requests.first)
        #expect(request.value(forHTTPHeaderField: "Authorization")
            == "Bearer tok-123")
        #expect(request.value(forHTTPHeaderField: "X-GitHub-Api-Version")
            == "2022-11-28")
        #expect(request.value(forHTTPHeaderField: "Accept")
            == "application/vnd.github+json")
    }

    @Test func requestsIgnoreTheLocalCache() async throws {
        let (service, http) = service { _ in
            MockHTTPClient.response(body: #"{"login":"me"}"#)
        }
        _ = try await service.currentUser()
        let request = try #require(await http.requests.first)
        #expect(request.cachePolicy == .reloadIgnoringLocalCacheData)
    }

    @Test func repositoryFetchesByIDAndDecodes() async throws {
        let json = """
        {"full_name":"o/r","name":"r","owner":{"login":"o"},
         "private":true,"default_branch":"dev"}
        """
        let (api, http) = service { _ in
            MockHTTPClient.response(body: json)
        }
        let found = try await api.repository("o/r")
        #expect(found.id == "o/r")
        #expect(found.owner == "o")
        #expect(found.isPrivate)
        #expect(found.defaultBranch == "dev")
        let url = try #require(await http.requests.first?.url)
        #expect(url.path == "/repos/o/r")
    }

    @Test func notModifiedGivesNilIssues() async throws {
        let (service, http) = service(Self.issuesRouter(probe: 304))
        let page = try await service.issues(in: repo, etag: "\"abc\"")
        #expect(page.issues == nil)
        #expect(page.etag == "\"abc\"")
        let requests = await http.requests
        #expect(requests.count == 1)
        #expect(requests[0].value(forHTTPHeaderField: "If-None-Match")
            == "\"abc\"")
    }

    @Test func probeSortsByUpdatedAndCollaboratorsNeedPush() async throws {
        let (issuesService, http) = service(Self.issuesRouter())
        _ = try await issuesService.issues(in: repo, etag: nil)
        let probe = try #require(await http.requests.first?.url)
        #expect(probe.query?.contains("sort=updated&direction=desc") == true)
        let (collab, collabHTTP) = service { _ in
            MockHTTPClient.response(body: "[{\"login\":\"me\"}]")
        }
        let logins = try await collab.collaborators(in: repo)
        #expect(logins == ["me"])
        let url = try #require(await collabHTTP.requests.first?.url)
        #expect(url.query?.contains("permission=push") == true)
    }

    @Test func decodesIssuesAndStatuses() async throws {
        let (service, _) = service(Self.issuesRouter())
        let page = try await service.issues(in: repo, etag: nil)
        let issues = try #require(page.issues)
        #expect(issues.map(\.number) == [1, 2, 3])
        #expect(issues[0].status == .backlog)  // Draft
        #expect(issues[0].pullRequestNumber == 9)
        #expect(issues[0].labels == ["bug"])
        #expect(issues[1].status == .inReview)
        #expect(issues[1].author == "ghost")
        #expect(issues[2].status == .done)  // closed without status
        #expect(page.etag == "\"abc\"")
        #expect(page.rateLimit.remaining == 4999)
    }

    @Test func rateLimitMapsToRateLimited() async {
        let (service, _) = service { _ in
            MockHTTPClient.response(
                403,
                headers: [
                    "x-ratelimit-remaining": "0",
                    "x-ratelimit-reset": "1800000000"
                ]
            )
        }
        await #expect(
            throws: GitHubError.rateLimited(
                until: Date(timeIntervalSince1970: 1_800_000_000)
            )
        ) {
            try await service.currentUser()
        }
    }

    @Test func forbiddenWithQuotaIsHTTPError() async {
        let (service, _) = service { _ in
            MockHTTPClient.response(
                403,
                headers: ["x-ratelimit-remaining": "10"]
            )
        }
        await #expect(throws: GitHubError.http(403)) {
            try await service.currentUser()
        }
    }

    @Test func offlineErrorsMap() {
        #expect(DefaultHTTPClient.map(URLError(.notConnectedToInternet))
            == .offline)
        #expect(DefaultHTTPClient.map(URLError(.networkConnectionLost))
            == .offline)
        #expect(DefaultHTTPClient.map(URLError(.badURL)) != .offline)
    }

    @Test func setStatusResolvesIDByNameAndCaches() async throws {
        let statuses = """
        {"data":{"repository":{"planningStatuses":{"nodes":[
          {"id":"IS_1","name":"Todo"},{"id":"IS_2","name":"In progress"}]}}}}
        """
        let (service, http) = service { request throws(GitHubError) in
            let body = String(
                decoding: request.httpBody ?? Data(),
                as: UTF8.self
            )
            if body.contains("planningStatuses") {
                return MockHTTPClient.response(body: statuses)
            }
            return MockHTTPClient.response(
                body: #"{"data":{"setIssueStatus":{"__typename":"X"}}}"#
            )
        }
        try await service.setStatus(.inProgress, of: issue())
        try await service.setStatus(.todo, of: issue())
        let bodies = await http.requests.map {
            String(decoding: $0.httpBody ?? Data(), as: UTF8.self)
        }
        #expect(bodies.count == 3)  // one lookup, two mutations
        #expect(bodies[1].contains("IS_2"))
        #expect(bodies[1].contains("I_7"))
        #expect(bodies[2].contains("IS_1"))
    }

    @Test func unknownStatusIsUnavailable() async {
        let (service, _) = service { _ in
            MockHTTPClient.response(
                body: """
                {"data":{"repository":{"planningStatuses":{"nodes":[]}}}}
                """
            )
        }
        await #expect(throws: GitHubError.statusUnavailable) {
            try await service.setStatus(.done, of: issue())
        }
    }

    @Test func decodesPullRequests() async throws {
        let json = """
        {"data":{"repository":{"closed":{"nodes":[]},"open":{"nodes":[
          {"number":9,"id":"PR_9","title":"P","headRefName":"b",
           "headRefOid":"sha","isDraft":true,"state":"OPEN",
           "commits":{"nodes":[{"commit":
             {"statusCheckRollup":{"state":"FAILURE"}}}]},
           "closingIssuesReferences":{"nodes":[{"number":4}]}}]}}}}
        """
        let (service, _) = service { _ in
            MockHTTPClient.response(body: json)
        }
        let pr = try #require(
            try await service.pullRequests(in: repo).first
        )
        #expect(pr.isDraft)
        #expect(pr.checks == .failing)
        #expect(pr.issueNumber == 4)
        #expect(pr.state == .open)
    }

    @Test func decodesBaseBranchForkAndMergeable() async throws {
        func decode(_ extra: String) async throws -> PullRequest {
            let json = """
            {"data":{"repository":{"closed":{"nodes":[]},"open":{"nodes":[
              {"number":9,"id":"PR_9","title":"P","headRefName":"b",
               "headRefOid":"sha","isDraft":false,"state":"OPEN",
               "commits":{"nodes":[]}\(extra)}]}}}}
            """
            let (service, _) = service { _ in
                MockHTTPClient.response(body: json)
            }
            return try #require(
                try await service.pullRequests(in: repo).first
            )
        }
        let conflicting = try await decode(
            ",\"baseRefName\":\"develop\",\"isCrossRepository\":true,"
                + "\"mergeable\":\"CONFLICTING\""
        )
        #expect(conflicting.baseBranch == "develop")
        #expect(conflicting.isFromFork)
        #expect(conflicting.mergeable == .conflicting)
        let clean = try await decode(",\"mergeable\":\"MERGEABLE\"")
        #expect(clean.mergeable == .mergeable)
        let unknown = try await decode(",\"mergeable\":\"UNKNOWN\"")
        #expect(unknown.mergeable == .unknown)
        let missing = try await decode("")
        #expect(missing.mergeable == .unknown)
        #expect(missing.baseBranch == "main")
        #expect(!missing.isFromFork)
    }

    @Test func joinsOpenAndClosedPullRequests() async throws {
        let json = """
        {"data":{"repository":{
          "open":{"nodes":[
            {"number":1,"id":"A","title":"P","headRefName":"b",
             "headRefOid":"s","isDraft":false,"state":"OPEN",
             "commits":{"nodes":[]}}]},
          "closed":{"nodes":[
            {"number":2,"id":"B","title":"P","headRefName":"c",
             "headRefOid":"s","isDraft":false,"state":"MERGED",
             "commits":{"nodes":[]}}]}}}}
        """
        let (service, _) = service { _ in
            MockHTTPClient.response(body: json)
        }
        let all = try await service.pullRequests(in: repo)
        #expect(all.map(\.number) == [1, 2])
        #expect(all[1].state == .merged)
    }

    @Test func decodesPullRequestFeedback() async throws {
        let json = """
        {"data":{"repository":{"closed":{"nodes":[]},"open":{"nodes":[
          {"number":9,"id":"PR_9","title":"P","headRefName":"b",
           "headRefOid":"sha","isDraft":false,"state":"OPEN",
           "commits":{"nodes":[]},
           "comments":{"nodes":[{"databaseId":1,"author":{"login":"me"},
             "body":"Talk","createdAt":"2026-12-16T10:00:00Z"}]},
           "reviews":{"nodes":[
             {"databaseId":2,"author":{"login":"me"},"body":"",
              "state":"APPROVED","submittedAt":"2026-12-16T10:01:00Z"},
             {"databaseId":3,"author":null,"body":"",
              "state":"CHANGES_REQUESTED",
              "submittedAt":"2026-12-16T10:02:00Z"}]},
           "reviewThreads":{"nodes":[
             {"isResolved":true,"comments":{"nodes":[
               {"databaseId":4,"author":{"login":"me"},"body":"Old",
                "createdAt":"2026-12-16T10:03:00Z","path":"a.swift",
                "line":1}]}},
             {"isResolved":false,"comments":{"nodes":[
               {"databaseId":5,"author":{"login":"me"},"body":"Fix",
                "createdAt":"2026-12-16T10:04:00Z","path":"b.swift",
                "line":7}]}}]}}]}}}}
        """
        let (service, _) = service { _ in
            MockHTTPClient.response(body: json)
        }
        let pr = try #require(
            try await service.pullRequests(in: repo).first
        )
        #expect(pr.feedback.map(\.id) == [1, 3, 5])
        #expect(pr.feedback[1].body == "Changes requested.")
        #expect(pr.feedback[1].author == "ghost")
        #expect(pr.feedback[2].path == "b.swift")
        #expect(pr.feedback[2].line == 7)
        #expect(pr.feedback[0].path == nil)
    }

    @Test func replyToReviewCommentPostsToTheRepliesPath() async throws {
        let (service, http) = service { _ in
            MockHTTPClient.response(201)
        }
        try await service.replyToReviewComment(
            "Done",
            commentID: 55,
            pullRequest: 9,
            in: repo
        )
        let request = try #require(await http.requests.first)
        #expect(request.httpMethod == "POST")
        #expect(request.url?.path
            == "/repos/o/r/pulls/9/comments/55/replies")
        let sent = try #require(request.httpBody)
        let object = try JSONSerialization.jsonObject(with: sent)
        #expect((object as? [String: String]) == ["body": "Done"])
    }

    private nonisolated static func commentJSON(_ ids: [Int]) -> String {
        let items = ids.map {
            """
            {"id":\($0),"user":{"login":"me"},"body":"c\($0)",
             "created_at":"2026-12-16T10:00:00Z"}
            """
        }
        return "[" + items.joined(separator: ",") + "]"
    }

    @Test func commentsFollowLinkPagination() async throws {
        let page2 = "https://api.github.com/repos/o/r/issues/1/comments"
            + "?per_page=100&page=2"
        let (service, http) = service { request throws(GitHubError) in
            if request.url?.query?.contains("page=2") == true {
                return MockHTTPClient.response(
                    body: Self.commentJSON([3])
                )
            }
            return MockHTTPClient.response(
                body: Self.commentJSON([1, 2]),
                headers: [
                    "Link": "<\(page2)>; rel=\"next\", "
                        + "<\(page2)>; rel=\"last\""
                ]
            )
        }
        let comments = try await service.comments(on: 1, in: repo)
        #expect(comments.map(\.id) == [1, 2, 3])
        let requests = await http.requests
        #expect(requests.count == 2)
        #expect(requests[1].url?.absoluteString == page2)
        #expect(
            requests[1].value(forHTTPHeaderField: "Authorization")
                == "Bearer tok-123"
        )
    }

    nonisolated private static func repositoryJSON(_ name: String) -> String {
        "[{\"full_name\":\"o/\(name)\",\"name\":\"\(name)\","
            + "\"owner\":{\"login\":\"o\"},\"private\":false,"
            + "\"default_branch\":\"main\"}]"
    }

    @Test func repositoriesFollowLinkPagination() async throws {
        let page2 = "https://api.github.com/user/repos"
            + "?per_page=100&sort=pushed&page=2"
        let (service, http) = service { request throws(GitHubError) in
            if request.url?.query?.contains("page=2") == true {
                return MockHTTPClient.response(body: Self.repositoryJSON("b"))
            }
            return MockHTTPClient.response(
                body: Self.repositoryJSON("a"),
                headers: ["Link": "<\(page2)>; rel=\"next\""]
            )
        }
        let repositories = try await service.repositories()
        #expect(repositories.map(\.id) == ["o/a", "o/b"])
        let requests = await http.requests
        #expect(requests.count == 2)
        #expect(requests[1].url?.absoluteString == page2)
    }

    @Test func collaboratorsFollowLinkPagination() async throws {
        let page2 = "https://api.github.com/repos/o/r/collaborators"
            + "?per_page=100&permission=push&page=2"
        let (service, http) = service { request throws(GitHubError) in
            if request.url?.query?.contains("page=2") == true {
                return MockHTTPClient.response(body: "[{\"login\":\"b\"}]")
            }
            return MockHTTPClient.response(
                body: "[{\"login\":\"a\"}]",
                headers: ["Link": "<\(page2)>; rel=\"next\""]
            )
        }
        let logins = try await service.collaborators(in: repo)
        #expect(logins == ["a", "b"])
        let requests = await http.requests
        #expect(requests.count == 2)
        #expect(requests[1].url?.absoluteString == page2)
    }

    @Test func commentsSinglePageMakesOneRequest() async throws {
        let (service, http) = service { _ in
            MockHTTPClient.response(body: Self.commentJSON([1]))
        }
        let comments = try await service.comments(on: 1, in: repo)
        #expect(comments.count == 1)
        #expect(await http.requests.count == 1)
    }

    @Test func paginationRefusesForeignHost() async throws {
        let (service, http) = service { _ in
            MockHTTPClient.response(
                body: Self.commentJSON([1]),
                headers: [
                    "Link": "<https://evil.example/x?page=2>; rel=\"next\""
                ]
            )
        }
        await #expect(throws: GitHubError.self) {
            _ = try await service.comments(on: 1, in: repo)
        }
        #expect(await http.requests.count == 1)
    }

    @Test func nextPageURLParsesLinkHeader() throws {
        func response(_ link: String?) -> HTTPURLResponse {
            let headers = link.map { ["Link": $0] } ?? [:]
            return MockHTTPClient.response(headers: headers).1
        }
        #expect(
            DefaultGitHubService.nextPageURL(
                from: response(
                    "<https://api.github.com/a?page=1>; rel=\"prev\", "
                        + "<https://api.github.com/a?page=9>; rel=\"last\""
                )
            ) == nil
        )
        #expect(
            DefaultGitHubService.nextPageURL(
                from: response(
                    "<https://api.github.com/a?page=1>; rel=\"prev\", "
                        + "<https://api.github.com/a?page=3>; rel=\"next\""
                )
            )?.absoluteString == "https://api.github.com/a?page=3"
        )
        #expect(DefaultGitHubService.nextPageURL(from: response(nil)) == nil)
    }

    @Test func errorsNeverContainTheToken() {
        let errors: [GitHubError] = [
            .notSignedIn, .offline, .notFound, .statusUnavailable,
            .http(500), .rateLimited(until: Date()), .decoding("x")
        ]
        for error in errors {
            #expect(
                !(error.errorDescription ?? "").contains("tok-123")
            )
        }
    }
}
