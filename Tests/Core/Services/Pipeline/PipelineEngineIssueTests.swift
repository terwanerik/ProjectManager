import Foundation
import Testing
@testable import ProjectManager

struct PipelineEngineIssueTests {
    private typealias F = PipelineFixtures

    @Test func newBacklogIssueIsTriaged() {
        let actions = F.actions(F.snapshot(issues: [F.issue(1)]))
        #expect(actions == [.startAgent(.triage, issue: 1, task: .triageNew)])
    }

    @Test func readyIssueIsNotTriagedAgain() {
        let issue = F.issue(1, labels: [IssueLabel.ready])
        #expect(F.actions(F.snapshot(issues: [issue])).isEmpty)
    }

    @Test func issueWithTriageRunIsNotTriagedAgain() {
        let snapshot = F.snapshot(
            issues: [F.issue(1)],
            runs: [F.run(.triage, .succeeded)]
        )
        #expect(F.actions(snapshot).isEmpty)
    }

    @Test func failedTriageIsRetried() {
        let snapshot = F.snapshot(
            issues: [F.issue(1)],
            runs: [F.run(.triage, .failed)]
        )
        #expect(
            F.actions(snapshot)
                == [.startAgent(.triage, issue: 1, task: .triageNew)]
        )
    }

    @Test func failedTriageStopsAtTheAttemptLimit() {
        let limit = RepositorySettings.defaults(for: F.repository.id)
            .attemptLimit
        let snapshot = F.snapshot(
            issues: [F.issue(1)],
            runs: (0..<limit).map { _ in F.run(.triage, .failed) }
        )
        #expect(F.actions(snapshot).isEmpty)
    }

    @Test func stoppedTriageIsNotRetried() {
        let snapshot = F.snapshot(
            issues: [F.issue(1)],
            runs: [F.run(.triage, .stopped)]
        )
        #expect(F.actions(snapshot).isEmpty)
    }

    @Test func issuesByOthersAreIgnored() {
        let snapshot = F.snapshot(
            issues: [
                F.issue(1, author: "stranger"),
                F.issue(2, status: .todo, labels: ["ready"], author: "x")
            ]
        )
        #expect(F.actions(snapshot).isEmpty)
    }

    @Test func allowedAuthorMatchIgnoresCase() {
        let snapshot = F.snapshot(
            issues: [F.issue(1, author: "Me")],
            allowed: ["me"]
        )
        #expect(F.actions(snapshot).count == 1)
    }

    @Test func todoWithoutReadyIsTriagedFirst() {
        let snapshot = F.snapshot(issues: [F.issue(1, status: .todo)])
        #expect(
            F.actions(snapshot)
                == [.startAgent(.triage, issue: 1, task: .triageNew)]
        )
    }

    @Test func readyTodoStartsCode() {
        let issue = F.issue(1, status: .todo, labels: ["ready"])
        #expect(
            F.actions(F.snapshot(issues: [issue]))
                == [
                    .setStatus(issue: 1, .inProgress),
                    .startAgent(
                    .code,
                    issue: 1,
                    task: .code(brief: nil, commentID: nil)
                )
                ]
        )
    }

    @Test func onlyTopReadyTodoStarts() {
        let snapshot = F.snapshot(
            issues: [
                F.issue(2, status: .todo, labels: ["ready"]),
                F.issue(1, status: .todo, labels: ["ready"])
            ]
        )
        let starts = F.actions(snapshot).filter {
            if case .startAgent = $0 { true } else { false }
        }
        #expect(
            starts == [
                .startAgent(
                    .code,
                    issue: 2,
                    task: .code(brief: nil, commentID: nil)
                )
            ]
        )
    }

    @Test func answeredIssueIsPickedUpOnceReadyAndUnblocked() {
        let issue = F.issue(1, status: .todo, labels: ["ready"])
        let starts = F.actions(F.snapshot(issues: [issue])).filter {
            if case .startAgent(.code, _, _) = $0 { true } else { false }
        }
        #expect(starts.count == 1)
    }

    @Test func blockedTodoDoesNotStart() {
        let issue = F.issue(1, status: .todo, labels: ["ready", "blocked"])
        #expect(F.actions(F.snapshot(issues: [issue])).isEmpty)
    }

    @Test func todoWithPullRequestDoesNotStart() {
        let snapshot = F.snapshot(
            issues: [F.issue(1, status: .todo, labels: ["ready"])],
            pullRequests: [F.pullRequest(5)]
        )
        #expect(F.actions(snapshot) == [.setStatus(issue: 1, .inReview)])
    }

    private func reviewActions(
        status: IssueStatus,
        runs: [AgentRun] = [],
        state: PullRequestState = .open
    ) -> [PipelineAction] {
        var pullRequest = F.pullRequest(5)
        pullRequest.state = state
        return F.actions(
            F.snapshot(
                issues: [F.issue(1, status: status, labels: ["ready"])],
                pullRequests: [pullRequest],
                runs: runs
            )
        )
    }

    @Test func todoWithOpenPullRequestMovesToReview() {
        #expect(
            reviewActions(status: .todo).contains(
                .setStatus(issue: 1, .inReview)
            )
        )
    }

    @Test func inProgressWithOpenPullRequestMovesToReview() {
        #expect(
            reviewActions(status: .inProgress).contains(
                .setStatus(issue: 1, .inReview)
            )
        )
    }

    @Test func activeRunKeepsTheStatus() {
        let actions = reviewActions(
            status: .inProgress,
            runs: [F.run(.code, .running)]
        )
        #expect(!actions.contains(.setStatus(issue: 1, .inReview)))
    }

    @Test func closedPullRequestDoesNotMoveIt() {
        let actions = reviewActions(status: .todo, state: .closed)
        #expect(!actions.contains(.setStatus(issue: 1, .inReview)))
    }

    @Test func inReviewIsNotSetAgain() {
        let actions = reviewActions(status: .inReview)
        #expect(!actions.contains(.setStatus(issue: 1, .inReview)))
    }

    @Test func activeCodeRunElsewhereBlocksStart() {
        let snapshot = F.snapshot(
            issues: [
                F.issue(1, status: .inProgress, labels: ["ready"]),
                F.issue(2, status: .todo, labels: ["ready"])
            ],
            runs: [F.run(.code, .running, issue: 1)]
        )
        #expect(F.actions(snapshot).isEmpty)
    }

    @Test func secondRunOnSameIssueNeverStarts() {
        let snapshot = F.snapshot(
            issues: [
                F.issue(1),
                F.issue(2, status: .todo, labels: ["ready"])
            ],
            runs: [
                F.run(.triage, .running, issue: 1),
                F.run(.test, .queued, issue: 2)
            ]
        )
        #expect(F.actions(snapshot).isEmpty)
    }

    @Test func attemptLimitAsksTheUser() {
        let snapshot = F.snapshot(
            issues: [F.issue(1, status: .todo, labels: ["ready"])],
            runs: (0..<3).map { _ in F.run(.code, .failed) }
        )
        let actions = F.actions(snapshot)
        #expect(actions.count == 2)
        guard case .askUser(let question) = actions[0] else {
            Testing.Issue.record("Expected a question")
            return
        }
        #expect(question.issueNumber == 1)
        #expect(question.kind == .answer)
        #expect(actions[1] == .addLabel(issue: 1, "blocked"))
    }

    @Test func answerNewerThanTheFailedRunsGoesToTriageFirst() {
        let issue = F.issue(1, status: .todo, labels: ["ready"])
        let runs = (0..<3).map { _ in
            F.run(.code, .failed, age: 100)
        }
        let snapshot = F.snapshot(
            issues: [issue],
            comments: [1: [F.comment(10)]],
            runs: runs
        )
        #expect(
            F.actions(snapshot) == [
                .startAgent(
                    .triage,
                    issue: 1,
                    task: .triageComment(commentID: 10)
                )
            ]
        )
    }

    @Test func codeStartsOnceTheAnswerIsProcessed() {
        let issue = F.issue(1, status: .todo, labels: ["ready"])
        let runs = (0..<3).map { _ in
            F.run(.code, .failed, age: 100)
        }
        let snapshot = F.snapshot(
            issues: [issue],
            comments: [1: [F.comment(10)]],
            runs: runs,
            processed: [10]
        )
        #expect(
            F.actions(snapshot).contains(
                .startAgent(
                    .code,
                    issue: 1,
                    task: .code(brief: nil, commentID: nil)
                )
            )
        )
    }

    // MARK: Stalled In progress

    private let codeStart = PipelineAction.startAgent(
        .code,
        issue: 1,
        task: .code(brief: nil, commentID: nil)
    )

    @Test func stalledInProgressStartsCodeWithoutSettingStatus() {
        let issue = F.issue(1, status: .inProgress, labels: ["ready"])
        #expect(F.actions(F.snapshot(issues: [issue])) == [codeStart])
    }

    @Test(arguments: [
        (["ready", "blocked"], "me"),
        ([], "me"),
        (["ready"], "stranger")
    ])
    func inProgressThatMayNotStartIsLeftAlone(
        labels: [String],
        author: String
    ) {
        let issue = F.issue(
            1,
            status: .inProgress,
            labels: labels,
            author: author
        )
        #expect(F.actions(F.snapshot(issues: [issue])).isEmpty)
    }

    @Test func inProgressWithOpenPullRequestStartsNoCode() {
        #expect(
            reviewActions(status: .inProgress)
                == [.setStatus(issue: 1, .inReview)]
        )
    }

    @Test func inProgressWithClosedPullRequestStartsNoCode() {
        let actions = reviewActions(status: .inProgress, state: .closed)
        #expect(actions.isEmpty)
    }

    @Test func stalledIssueAtTheAttemptLimitAsksTheUser() {
        let snapshot = F.snapshot(
            issues: [F.issue(1, status: .inProgress, labels: ["ready"])],
            runs: (0..<3).map { _ in F.run(.code, .failed) }
        )
        let actions = F.actions(snapshot)
        #expect(actions.count == 2)
        guard case .askUser(let question) = actions.first else {
            Testing.Issue.record("Expected a question")
            return
        }
        #expect(question.issueNumber == 1)
        #expect(actions.last == .addLabel(issue: 1, "blocked"))
    }

    @Test func stalledIssueStartsBeforeAReadyTodo() {
        let snapshot = F.snapshot(
            issues: [
                F.issue(2, status: .todo, labels: ["ready"]),
                F.issue(1, status: .inProgress, labels: ["ready"])
            ]
        )
        #expect(F.actions(snapshot) == [codeStart])
    }
}
