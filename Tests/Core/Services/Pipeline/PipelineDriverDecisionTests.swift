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
    }

    private func rig(
        reply: String = "",
        pullRequests: [PullRequest] = [],
        issues: [ProjectManager.Issue] = [F.issue(1, status: .inProgress)],
        engine: any PipelineEngine = MockPipelineEngine()
    ) -> Rig {
        let id = F.repository.id
        let workspace = Workspace(
            repositories: [F.repository],
            issues: [id: issues],
            pullRequests: [id: pullRequests],
            settings: AppSettings(
                repositories: F.settingsWithFolder([])
            ),
            syncedRepositories: [id]
        )
        let github = MockGitHubService(
            issues: [id: issues],
            pullRequests: [id: pullRequests],
            collaborators: [id: ["me"]]
        )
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
            github: github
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
                        task: .prFeedback(
                            pullRequest: 5,
                            baseBranch: "main",
                            commentIDs: [10, 11]
                        )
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

    @Test func codeDecisionStartsTheCodeAgent() async {
        let rig = rig(
            reply: "Change the title.\nPM-DECISION: code",
            pullRequests: [F.pullRequest(5, isDraft: false)],
            engine: triageComment
        )
        await rig.driver.tick(F.repository)
        await rig.driver.waitForRuns()
        #expect(roles(rig) == [.triage, .code])
    }

    @Test func longReplyWithCodeDecisionStartsTheCodeAgent() async {
        let rig = rig(
            reply: String(repeating: "Change the title. ", count: 40)
                + "\nPM-DECISION: code",
            pullRequests: [F.pullRequest(5, isDraft: false)],
            engine: triageComment
        )
        await rig.driver.tick(F.repository)
        await rig.driver.waitForRuns()
        #expect(roles(rig) == [.triage, .code])
    }

    private func expectAsked(_ rig: Rig) {
        #expect(roles(rig) == [.triage])
        let posted = rig.workspace.comments[F.repository.id]?[1] ?? []
        #expect(posted.count == 1)
        #expect(posted.first?.marker?.role == .triage)
        #expect(posted.first?.isFromAgent == true)
        #expect(
            posted.first?.body.contains(PipelineText.noDecision(issue: 1))
                == true
        )
        let history = rig.workspace.history[F.repository.id]?[1] ?? []
        #expect(history.filter { $0.text == "Commented: blocked" }.count == 1)
        let labels = rig.workspace.issues[F.repository.id]?
            .first { $0.number == 1 }?.labels ?? []
        #expect(labels.contains(IssueLabel.blocked))
    }

    @Test func unknownDecisionCommentsAndBlocks() async {
        let rig = rig(
            reply: "PM-DECISION: merge",
            pullRequests: [F.pullRequest(5)],
            engine: triageComment
        )
        await rig.driver.tick(F.repository)
        await rig.driver.waitForRuns()
        expectAsked(rig)
    }

    @Test func missingDecisionCommentsAndBlocks() async {
        let rig = rig(reply: "No idea.", engine: triageComment)
        await rig.driver.tick(F.repository)
        await rig.driver.waitForRuns()
        expectAsked(rig)
    }

    // MARK: Ready safeguard

    private static let unblockedBody = """
        Original

        ## Analysis
        **Plan** x
        **Blocking:** none
        """

    private func readyCalls(
        labels: [String],
        body: String
    ) async -> [String] {
        var issue = F.issue(1, status: .backlog, labels: labels)
        issue.body = body
        let rig = rig(
            reply: "Fine.\nPM-DECISION: answer",
            issues: [issue],
            engine: triageComment
        )
        await rig.driver.tick(F.repository)
        await rig.driver.waitForRuns()
        return await rig.github.calls.filter { $0.hasPrefix("addLabel") }
    }

    @Test func unblockedTriageAddsReady() async {
        let calls = await readyCalls(labels: [], body: Self.unblockedBody)
        #expect(calls.count == 1)
        #expect(calls.first?.hasSuffix("ready") == true)
    }

    @Test func blockedIssueDoesNotGetReady() async {
        let calls = await readyCalls(
            labels: [IssueLabel.blocked],
            body: Self.unblockedBody
        )
        #expect(calls.isEmpty)
    }

    @Test func openQuestionDoesNotGetReady() async {
        let calls = await readyCalls(
            labels: [],
            body: "## Analysis\n**Blocking:** Which API?"
        )
        #expect(calls.isEmpty)
    }

    @Test func readyIssueGetsNoDuplicateLabel() async {
        let calls = await readyCalls(
            labels: [IssueLabel.ready],
            body: Self.unblockedBody
        )
        #expect(calls.isEmpty)
    }

    // MARK: Another pull request in the way

    private let codeReply = "Change it.\nPM-DECISION: code"

    private func comments(_ rig: Rig) -> [ProjectManager.Comment] {
        rig.workspace.comments[F.repository.id]?[1] ?? []
    }

    @Test func codeDecisionWithAnotherBranchExplainsInsteadOfStarting() async {
        let rig = rig(
            reply: codeReply,
            pullRequests: [F.pullRequest(5, headBranch: "feature/x")],
            engine: triageComment
        )
        await rig.driver.tick(F.repository)
        await rig.driver.waitForRuns()
        #expect(roles(rig) == [.triage])
        let posted = comments(rig)
        #expect(posted.count == 1)
        #expect(posted.first?.body.contains("#5") == true)
        #expect(posted.first?.body.contains("feature/x") == true)
        #expect(posted.first?.isFromAgent == true)
        let calls = await rig.github.calls
        #expect(calls.filter { $0.hasPrefix("postComment") }.count == 1)
    }

    @Test func failedExplanationStillDoesNotStartCode() async {
        let rig = rig(
            reply: codeReply,
            pullRequests: [F.pullRequest(5, headBranch: "feature/x")],
            engine: triageComment
        )
        await rig.github.setPostCommentError(.offline)
        await rig.driver.tick(F.repository)
        await rig.driver.waitForRuns()
        #expect(roles(rig) == [.triage])
        #expect(comments(rig).isEmpty)
    }

    @Test func answerDecisionWithAnotherBranchStillAnswers() async {
        let rig = rig(
            reply: "Just a question.\nPM-DECISION: answer",
            pullRequests: [F.pullRequest(5, headBranch: "feature/x")],
            engine: triageComment
        )
        await rig.driver.tick(F.repository)
        await rig.driver.waitForRuns()
        #expect(roles(rig) == [.triage, .comment])
    }

    @Test func codeStartsWhenTheOtherPullRequestDoesNotCount() async {
        let others = [
            F.pullRequest(5, state: .merged, headBranch: "feature/x"),
            F.pullRequest(6, state: .closed, headBranch: "feature/y"),
            F.pullRequest(7, issue: 2, headBranch: "feature/z"),
            F.pullRequest(8, headBranch: "feature/w"),
            F.pullRequest(9)
        ]
        let rig = rig(
            reply: codeReply,
            pullRequests: others,
            engine: triageComment
        )
        await rig.driver.tick(F.repository)
        await rig.driver.waitForRuns()
        #expect(roles(rig) == [.triage, .code])
        #expect(comments(rig).isEmpty)
    }

    @Test func forkNamedLikeOursStillBlocksCode() async {
        let rig = rig(
            reply: codeReply,
            pullRequests: [F.pullRequest(5, isFromFork: true)],
            engine: triageComment
        )
        await rig.driver.tick(F.repository)
        await rig.driver.waitForRuns()
        #expect(roles(rig) == [.triage])
        #expect(comments(rig).count == 1)
    }

    // MARK: Escalation comments

    @Test func escalationCommentIsPostedOnceThroughGitHub() async {
        let rig = rig(reply: "No idea.", engine: triageComment)
        await rig.driver.tick(F.repository)
        await rig.driver.waitForRuns()
        let calls = await rig.github.calls
        #expect(calls.filter { $0.hasPrefix("postComment") }.count == 1)
        #expect(calls.contains { $0.hasPrefix("addLabel") })
    }

    @Test func escalationCommentIsNotHumanInputOnTheNextTick() async {
        let rig = rig(reply: "No idea.", engine: triageComment)
        await rig.driver.tick(F.repository)
        await rig.driver.waitForRuns()
        let posted = rig.workspace.comments[F.repository.id]?[1] ?? []
        guard let body = posted.first?.body else {
            Testing.Issue.record("Expected a posted comment")
            return
        }
        #expect(AgentMarker.parse(body) != nil)
        let actions = F.actions(
            F.snapshot(
                issues: [F.issue(1, status: .inProgress, labels: [])],
                comments: [1: [F.comment(10, body: body)]]
            )
        )
        let startsAgent = actions.contains {
            if case .startAgent = $0 { true } else { false }
        }
        #expect(!startsAgent)
        #expect(actions.contains(.markProcessed(commentID: 10)))
    }

    @Test func failedEscalationPostAddsNoLabel() async {
        let rig = rig(reply: "No idea.", engine: triageComment)
        await rig.github.setPostCommentError(.offline)
        await rig.driver.tick(F.repository)
        await rig.driver.waitForRuns()
        let calls = await rig.github.calls
        #expect(!calls.contains { $0.hasPrefix("addLabel") })
        let labels = rig.workspace.issues[F.repository.id]?
            .first { $0.number == 1 }?.labels ?? []
        #expect(!labels.contains(IssueLabel.blocked))
        #expect(rig.workspace.comments[F.repository.id]?[1] == nil)
    }
}
