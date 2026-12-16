import Foundation
import Testing
@testable import ProjectManager

@MainActor
struct PipelineDriverDecisionTests {
    private typealias F = PipelineFixtures

    private struct Rig {
        let driver: PipelineDriver
        let workspace: Workspace
        let github: MockGitHubService
        let actions: MockActionsService
    }

    private func rig(
        reply: String = "",
        pullRequests: [PullRequest] = [],
        issues: [ProjectManager.Issue] = [F.issue(1, status: .inProgress)],
        questions: [Question] = [],
        settings: [RepositorySettings] = [],
        engine: any PipelineEngine = MockPipelineEngine()
    ) -> Rig {
        let id = F.repository.id
        let workspace = Workspace(
            repositories: [F.repository],
            issues: [id: issues],
            pullRequests: [id: pullRequests],
            settings: AppSettings(
                repositories: F.settingsWithFolder(settings)
            ),
            questions: questions,
            syncedRepositories: [id]
        )
        let github = MockGitHubService(
            pullRequests: [id: pullRequests],
            collaborators: [id: ["me"]]
        )
        let actions = MockActionsService()
        let runner = MockAgentRunner(
            events: [
                .started(sessionID: UUID()),
                .finished(
                    AgentOutcome(
                        exitCode: 0,
                        resultText: reply,
                        costUSD: nil,
                        timedOut: false
                    )
                )
            ]
        )
        let root = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        let driver = PipelineDriver(
            workspace: workspace,
            github: github,
            actions: actions,
            runner: runner,
            worktrees: MockWorktreeService(),
            runStore: MockRunStore(),
            paths: AppPaths(root: root),
            writeSettings: { $0.appending(path: "settings.json") },
            engine: engine
        )
        return Rig(
            driver: driver,
            workspace: workspace,
            github: github,
            actions: actions
        )
    }

    private let triageComment = MockPipelineEngine(
        actions: [
            .startAgent(.triage, issue: 1, task: .triageComment(commentID: 10))
        ]
    )

    private func roles(_ rig: Rig) -> [AgentRole] {
        rig.workspace.runs.map(\.role)
    }

    // MARK: Review feedback

    @Test func feedbackRunRepliesOnlyToThreadCommentsItWasGiven() async {
        let feedback = [
            F.comment(10, path: "A.swift"),
            F.comment(11),
            F.comment(12, path: "B.swift")
        ]
        let rig = rig(
            reply: """
                Done.
                PM-REPLY 10: Fixed it.
                PM-REPLY 11: Conversation, no thread.
                PM-REPLY 12: Not part of this run.
                """,
            pullRequests: [F.pullRequest(5, feedback: feedback)],
            engine: MockPipelineEngine(
                actions: [
                    .startAgent(
                        .code,
                        issue: 1,
                        task: .prFeedback(pullRequest: 5, commentIDs: [10, 11])
                    )
                ]
            )
        )
        await rig.driver.tick(F.repository)
        await rig.driver.waitForRuns()
        let replies = await rig.github.calls
            .filter { $0.hasPrefix("replyToReviewComment") }
        #expect(replies.count == 1)
        #expect(replies.first?.contains("#5 10: ") == true)
    }

    // MARK: Decisions

    @Test func answerDecisionStartsTheCommentAgent() async {
        let rig = rig(
            reply: "Just a question.\nPM-DECISION: answer",
            engine: triageComment
        )
        await rig.driver.tick(F.repository)
        await rig.driver.waitForRuns()
        #expect(roles(rig) == [.triage, .comment])
    }

    @Test func codeDecisionConvertsTheReadyPullRequestToDraft() async {
        let pullRequest = F.pullRequest(5, isDraft: false)
        let rig = rig(
            reply: "Change the title.\nPM-DECISION: code",
            pullRequests: [pullRequest],
            engine: triageComment
        )
        await rig.driver.tick(F.repository)
        await rig.driver.waitForRuns()
        #expect(roles(rig) == [.triage, .code])
        #expect(await rig.github.calls.contains("convertToDraft #5"))
        let stored = rig.workspace.pullRequests[F.repository.id]?.first
        #expect(stored?.isDraft == true)
    }

    @Test func testDecisionDispatchesTheTestWorkflow() async {
        let rig = rig(
            reply: "Run it again.\nPM-DECISION: test",
            pullRequests: [F.pullRequest(5)],
            engine: triageComment
        )
        await rig.driver.tick(F.repository)
        await rig.driver.waitForRuns()
        #expect(roles(rig) == [.triage])
        let calls = await rig.actions.calls
        #expect(calls.contains { $0.contains("pm-test.yml pm/issue-1") })
    }

    @Test func buildDecisionDispatchesTheBuildWorkflow() async {
        let rig = rig(
            reply: "PM-DECISION: build",
            pullRequests: [F.pullRequest(5)],
            engine: triageComment
        )
        await rig.driver.tick(F.repository)
        await rig.driver.waitForRuns()
        let calls = await rig.actions.calls
        #expect(calls.contains { $0.contains("pm-build.yml") })
    }

    @Test func unknownDecisionDoesNothing() async {
        let rig = rig(
            reply: "PM-DECISION: merge",
            pullRequests: [F.pullRequest(5)],
            engine: triageComment
        )
        await rig.driver.tick(F.repository)
        await rig.driver.waitForRuns()
        #expect(roles(rig) == [.triage])
        #expect(await rig.actions.calls.isEmpty)
    }

    @Test func missingDecisionDoesNothing() async {
        let rig = rig(reply: "No idea.", engine: triageComment)
        await rig.driver.tick(F.repository)
        await rig.driver.waitForRuns()
        #expect(roles(rig) == [.triage])
    }

    // MARK: Questions

    private func question(
        _ id: Int,
        _ kind: QuestionKind
    ) -> Question {
        Question(
            id: id,
            repositoryID: F.repository.id,
            issueNumber: 1,
            role: .code,
            prompt: "?",
            options: [],
            kind: kind
        )
    }

    @Test func answeredQuestionIsDropped() async {
        let rig = rig(
            issues: [F.issue(1, labels: [])],
            questions: [question(1, .answer)]
        )
        await rig.driver.tick(F.repository)
        #expect(rig.workspace.questions.isEmpty)
    }

    @Test func questionOnBlockedIssueStays() async {
        let rig = rig(
            issues: [F.issue(1, labels: ["blocked"])],
            questions: [question(1, .answer)]
        )
        await rig.driver.tick(F.repository)
        #expect(rig.workspace.questions.count == 1)
    }

    @Test func approvedChangeDropsItsQuestion() async {
        var settings = RepositorySettings.defaults(for: F.repository.id)
        settings.approvedChanges = ["5@sha1"]
        let approved = question(5, .approval(prNumber: 5, sha: "sha1"))
        let pending = question(6, .approval(prNumber: 6, sha: "sha1"))
        let rig = rig(
            questions: [approved, pending],
            settings: [settings]
        )
        await rig.driver.tick(F.repository)
        #expect(rig.workspace.questions == [pending])
    }
}
