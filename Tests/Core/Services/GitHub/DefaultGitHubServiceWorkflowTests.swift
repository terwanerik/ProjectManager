import Foundation
import Testing
@testable import ProjectManager

struct DefaultGitHubServiceWorkflowTests {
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
            tokens: MockTokenProvider(token: "tok"),
            http: http
        )
        return (service, http)
    }

    private func body(_ request: URLRequest) -> [String: Any] {
        let data = request.httpBody ?? Data()
        let object = try? JSONSerialization.jsonObject(with: data)
        return object as? [String: Any] ?? [:]
    }

    @Test func defaultBranchReadsRepositoryThenRef() async throws {
        let (service, http) = service { request throws(GitHubError) in
            let path = request.url?.path ?? ""
            if path.hasSuffix("/git/ref/heads/trunk") {
                return MockHTTPClient.response(
                    body: #"{"object":{"sha":"abc"}}"#
                )
            }
            return MockHTTPClient.response(
                body: """
                {"full_name":"o/r","name":"r","private":false,
                 "default_branch":"trunk","owner":{"login":"o"}}
                """
            )
        }
        let head = try await service.defaultBranch(of: repo)
        #expect(head == BranchHead(name: "trunk", sha: "abc"))
        let paths = await http.requests.map { $0.url?.path ?? "" }
        #expect(paths == ["/repos/o/r", "/repos/o/r/git/ref/heads/trunk"])
    }

    @Test func createBranchPostsRef() async throws {
        let (service, http) = service { _ in MockHTTPClient.response(201) }
        try await service.createBranch("pm/workflows", at: "abc", in: repo)
        let request = try #require(await http.requests.first)
        #expect(request.httpMethod == "POST")
        #expect(request.url?.path == "/repos/o/r/git/refs")
        let sent = body(request)
        #expect(sent["ref"] as? String == "refs/heads/pm/workflows")
        #expect(sent["sha"] as? String == "abc")
    }

    @Test func createBranchTreatsExistingAsSuccess() async throws {
        let (service, _) = service { _ in MockHTTPClient.response(422) }
        try await service.createBranch("pm/workflows", at: "abc", in: repo)
    }

    @Test func createBranchStillThrowsOtherErrors() async {
        let (service, _) = service { _ in MockHTTPClient.response(500) }
        await #expect(throws: GitHubError.http(500)) {
            try await service.createBranch("b", at: "abc", in: repo)
        }
    }

    @Test func fileSHAReadsContentsOnBranch() async throws {
        let (service, http) = service { _ in
            MockHTTPClient.response(body: #"{"sha":"f1"}"#)
        }
        let sha = try await service.fileSHA(
            ".github/workflows/pm-build.yml",
            branch: "pm/workflows",
            in: repo
        )
        #expect(sha == "f1")
        let request = try #require(await http.requests.first)
        #expect(request.httpMethod == "GET")
        #expect(
            request.url?.absoluteString
                == "https://api.github.com/repos/o/r/contents/"
                + ".github/workflows/pm-build.yml?ref=pm/workflows"
        )
    }

    @Test func fileSHAIsNilWhenMissing() async throws {
        let (service, _) = service { _ in MockHTTPClient.response(404) }
        let sha = try await service.fileSHA("x.yml", branch: "b", in: repo)
        #expect(sha == nil)
    }

    @Test func putFileSendsBase64AndSHA() async throws {
        let (service, http) = service { _ in MockHTTPClient.response(200) }
        try await service.putFile(
            "a.yml",
            contents: "hi",
            message: "msg",
            branch: "b",
            sha: "f1",
            in: repo
        )
        try await service.putFile(
            "a.yml",
            contents: "hi",
            message: "msg",
            branch: "b",
            sha: nil,
            in: repo
        )
        let requests = await http.requests
        #expect(requests[0].httpMethod == "PUT")
        #expect(requests[0].url?.path == "/repos/o/r/contents/a.yml")
        let first = body(requests[0])
        #expect(first["content"] as? String == "aGk=")
        #expect(first["message"] as? String == "msg")
        #expect(first["branch"] as? String == "b")
        #expect(first["sha"] as? String == "f1")
        #expect(body(requests[1])["sha"] == nil)
    }

    @Test func openPullRequestReturnsHTMLURL() async throws {
        let (service, http) = service { _ in
            MockHTTPClient.response(
                201,
                body: #"{"html_url":"https://github.com/o/r/pull/9"}"#
            )
        }
        let url = try await service.openPullRequest(
            title: "T",
            body: "B",
            head: "pm/workflows",
            base: "main",
            in: repo
        )
        #expect(url.absoluteString == "https://github.com/o/r/pull/9")
        let request = try #require(await http.requests.first)
        #expect(request.httpMethod == "POST")
        #expect(request.url?.path == "/repos/o/r/pulls")
        #expect(body(request)["head"] as? String == "pm/workflows")
        #expect(body(request)["base"] as? String == "main")
    }

    @Test func openPullRequestFindsTheExistingOneOn422() async throws {
        let (service, http) = service { request throws(GitHubError) in
            if request.httpMethod == "POST" {
                return MockHTTPClient.response(422)
            }
            return MockHTTPClient.response(
                body: #"[{"html_url":"https://github.com/o/r/pull/4"}]"#
            )
        }
        let url = try await service.openPullRequest(
            title: "T",
            body: "B",
            head: "pm/workflows",
            base: "main",
            in: repo
        )
        #expect(url.absoluteString == "https://github.com/o/r/pull/4")
        let last = try #require(await http.requests.last)
        #expect(last.httpMethod == "GET")
        #expect(
            last.url?.absoluteString
                == "https://api.github.com/repos/o/r/pulls"
                + "?head=o:pm/workflows&state=open"
        )
    }
}
