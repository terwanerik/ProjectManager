import Foundation
import Testing
@testable import ProjectManager

@MainActor
struct DefaultActionsServiceTests {
    private let repository = Repository(
        id: "o/r",
        owner: "o",
        name: "r",
        isPrivate: true,
        defaultBranch: "main"
    )

    private func makeService(
        client: MockActionsHTTPClient,
        token: MockTokenProvider = MockTokenProvider()
    ) -> DefaultActionsService {
        DefaultActionsService(
            http: ActionsHTTP(tokenProvider: token, client: client)
        )
    }

    private func run(
        id: Int,
        path: String,
        status: String = "completed",
        conclusion: String? = "success",
        pull: Bool = true
    ) -> String {
        let conclusionJSON = conclusion.map { "\"\($0)\"" } ?? "null"
        let pulls = pull ? "[{\"number\": 58}]" : "[]"
        return """
        {"id": \(id), "name": "N", "path": "\(path)",
         "head_branch": "issue/1", "head_sha": "abc",
         "status": "\(status)", "conclusion": \(conclusionJSON),
         "html_url": "https://github.com/o/r/actions/runs/\(id)",
         "created_at": "2026-12-16T09:00:00Z", "pull_requests": \(pulls)}
        """
    }

    @Test func workflowsMarkManagedFiles() async throws {
        let client = MockActionsHTTPClient()
        await client.setResponse(
            """
            [{"name": "pm-build.yml", "path": ".github/workflows/pm-build.yml",
              "type": "file"},
             {"name": "ci.yml", "path": ".github/workflows/ci.yml",
              "type": "file"},
             {"name": "sub", "path": ".github/workflows/sub", "type": "dir"}]
            """,
            for: "GET /repos/o/r/contents/.github/workflows"
        )
        let files = try await makeService(client: client)
            .workflows(in: repository)
        #expect(files.map(\.name) == ["Build", "ci"])
        #expect(files.map(\.isManaged) == [true, false])
    }

    @Test func missingWorkflowFolderIsEmpty() async throws {
        let client = MockActionsHTTPClient()
        let files = try await makeService(client: client)
            .workflows(in: repository)
        #expect(files.isEmpty)
    }

    @Test func runsMapRolesStatusAndPullRequest() async throws {
        let client = MockActionsHTTPClient()
        let body = [
            run(id: 1, path: ".github/workflows/pm-build.yml"),
            run(
                id: 2,
                path: ".github/workflows/pm-test.yml",
                status: "in_progress",
                conclusion: nil
            ),
            run(
                id: 3,
                path: ".github/workflows/ci.yml@refs/heads/main",
                conclusion: "timed_out",
                pull: false
            )
        ].joined(separator: ",")
        await client.setResponse(
            "{\"workflow_runs\": [\(body)]}",
            for: "GET /repos/o/r/actions/runs?per_page=30"
        )
        let runs = try await makeService(client: client).runs(in: repository)
        #expect(runs.map(\.role) == [.build, .test, nil])
        #expect(runs[0].conclusion == .success)
        #expect(runs[1].status == .inProgress)
        #expect(runs[1].conclusion == nil)
        #expect(runs[0].pullRequestNumber == 58)
        #expect(runs[2].conclusion == .failure)
        #expect(runs[2].pullRequestNumber == nil)
        #expect(runs[2].workflowPath == ".github/workflows/ci.yml")
    }

    @Test func dispatchPostsRefAndInputs() async throws {
        let client = MockActionsHTTPClient()
        await client.setResponse(
            "",
            status: 204,
            for: "POST /repos/o/r/actions/workflows/pm-test.yml/dispatches"
        )
        try await makeService(client: client).dispatch(
            workflowPath: ".github/workflows/pm-test.yml",
            ref: "issue/1",
            inputs: ["pr": "58"],
            in: repository
        )
        let request = try #require(await client.requests.last)
        #expect(request.httpMethod == "POST")
        #expect(
            request.value(forHTTPHeaderField: "Authorization")
                == "Bearer mock-token"
        )
        let body = String(
            decoding: try #require(request.httpBody),
            as: UTF8.self
        )
        #expect(body == "{\"inputs\":{\"pr\":\"58\"},\"ref\":\"issue/1\"}")
    }

    @Test func logComesFromTheFirstFailedJob() async throws {
        let client = MockActionsHTTPClient()
        await client.setResponse(
            """
            {"jobs": [{"id": 10, "conclusion": "success"},
                      {"id": 11, "conclusion": "failure"}]}
            """,
            for: "GET /repos/o/r/actions/runs/7/jobs"
        )
        await client.setResponse(
            "boom",
            for: "GET /repos/o/r/actions/jobs/11/logs"
        )
        let workflowRun = WorkflowRun(
            id: 7,
            repositoryID: "o/r",
            workflowName: "Build",
            workflowPath: ".github/workflows/pm-build.yml",
            role: .build,
            headBranch: "b",
            headSHA: "s",
            status: .completed,
            conclusion: .failure,
            url: URL(filePath: "/x"),
            createdAt: Date(timeIntervalSince1970: 0),
            pullRequestNumber: nil
        )
        let text = try await makeService(client: client).log(of: workflowRun)
        #expect(text == "boom")
    }

    @Test func tokenFailureIsNotSignedIn() async {
        let token = MockTokenProvider()
        await token.setError(.notSignedIn)
        let service = makeService(
            client: MockActionsHTTPClient(),
            token: token
        )
        await #expect(throws: ActionsError.notSignedIn) {
            try await service.runs(in: repository)
        }
    }

    @Test func serverErrorIsHTTPStatus() async {
        let client = MockActionsHTTPClient()
        await client.setResponse(
            "",
            status: 500,
            for: "GET /repos/o/r/actions/runs?per_page=30"
        )
        let service = makeService(client: client)
        await #expect(throws: ActionsError.http(500)) {
            try await service.runs(in: repository)
        }
    }
}

struct WorkflowTemplatesTests {
    @Test func templatesAreDispatchableOnOurRunner() {
        for role in [AgentRole.build, .test] {
            let text = WorkflowTemplates.contents(for: role) ?? ""
            #expect(text.contains("workflow_dispatch"))
            #expect(text.contains("pr:"))
            #expect(text.contains("[self-hosted, macOS, pm]"))
            #expect(text.contains("xcbeautify"))
        }
        #expect(WorkflowTemplates.contents(for: .code) == nil)
    }
}
