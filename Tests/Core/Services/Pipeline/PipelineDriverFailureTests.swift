import Foundation
import Testing
@testable import ProjectManager

private actor QuietRunner: AgentRunner {
    func start(_ request: AgentRunRequest) async -> AsyncStream<AgentEvent> {
        AsyncStream { continuation in
            continuation.yield(
                .finished(
                    AgentOutcome(
                        exitCode: 0,
                        resultText: "",
                        costUSD: nil,
                        timedOut: false
                    )
                )
            )
            continuation.finish()
        }
    }

    func stop(runID: UUID) async {}
}

@MainActor
struct PipelineDriverFailureTests {
    private typealias F = PipelineFixtures

    private struct Rig {
        let driver: PipelineDriver
        let workspace: Workspace
        let github: MockGitHubService
    }

    private func rig(
        actions: [PipelineAction],
        workflowRuns: [WorkflowRun] = []
    ) -> Rig {
        let id = F.repository.id
        let issues = [F.issue(1, status: .inProgress)]
        let pullRequests = [F.pullRequest(5)]
        let workspace = Workspace(
            repositories: [F.repository],
            issues: [id: issues],
            pullRequests: [id: pullRequests],
            workflowRuns: [id: workflowRuns],
            settings: AppSettings(repositories: F.settingsWithFolder([])),
            syncedRepositories: [id]
        )
        let github = MockGitHubService(
            issues: [id: issues],
            pullRequests: [id: pullRequests],
            collaborators: [id: ["me"]]
        )
        let root = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        let driver = PipelineDriver(
            workspace: workspace,
            github: github,
            actions: MockActionsService(logText: "line1\nerror: boom"),
            runner: QuietRunner(),
            worktrees: MockWorktreeService(),
            runStore: MockRunStore(),
            paths: AppPaths(root: root),
            writeSettings: { $0.appending(path: "settings.json") },
            engine: MockPipelineEngine(actions: actions)
        )
        return Rig(driver: driver, workspace: workspace, github: github)
    }

    @Test func fixFailureCommentsOnThePullRequest() async {
        let failed = F.workflowRun(
            7,
            .build,
            conclusion: .failure,
            pullRequest: 5
        )
        let rig = rig(
            actions: [
                .startAgent(
                    .code,
                    issue: 1,
                    task: .fixFailure(workflowRunID: 7)
                )
            ],
            workflowRuns: [failed]
        )
        await rig.driver.tick(F.repository)
        await rig.driver.waitForRuns()
        let calls = await rig.github.calls
        #expect(calls.contains("postComment o/r#5"))
        let comments = await rig.github.commentLists["o/r"]?[5] ?? []
        let body = comments.first?.body ?? ""
        #expect(body.contains("Build failed:"))
        #expect(body.contains("error: boom"))
        #expect(body.contains("The Code agent is fixing it."))
        #expect(AgentMarker.parse(body)?.role == .build)
    }

    @Test func fileIssueCreatesABacklogIssueWithTheLog() async {
        let failed = WorkflowRun(
            id: 9,
            repositoryID: F.repository.id,
            workflowName: "Publish",
            workflowPath: ".github/workflows/pm-publish.yml",
            role: nil,
            headBranch: "main",
            headSHA: "1234567890",
            status: .completed,
            conclusion: .failure,
            url: URL(filePath: "/run"),
            createdAt: F.now,
            pullRequestNumber: nil
        )
        let rig = rig(
            actions: [
                .fileIssue(
                    title: "Publish failed",
                    body: "Body",
                    sourceRunID: 9
                )
            ],
            workflowRuns: [failed]
        )
        await rig.driver.tick(F.repository)
        let calls = await rig.github.calls
        #expect(calls.contains("createIssue o/r"))
        #expect(calls.contains("setStatus o/r#2 backlog"))
        let created = rig.workspace.issues["o/r"]?.last
        #expect(created?.title == "Publish failed")
        #expect(created?.body.contains("error: boom") == true)
    }
}
