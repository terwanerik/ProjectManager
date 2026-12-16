import Foundation
import Testing
@testable import ProjectManager

@MainActor
struct BoardViewModelTests {
    private let repo = Repository(
        id: "o/r",
        owner: "o",
        name: "r",
        isPrivate: false,
        defaultBranch: "main"
    )

    private func issue(
        _ number: Int,
        _ status: IssueStatus,
        title: String = "Title",
        labels: [String] = [],
        author: String = "me",
        pullRequest: Int? = nil,
        age: TimeInterval = 0
    ) -> ProjectManager.Issue {
        ProjectManager.Issue(
            number: number,
            nodeID: "n\(number)",
            repositoryID: repo.id,
            title: title,
            body: "",
            author: author,
            status: status,
            labels: labels,
            assignees: [],
            pullRequestNumber: pullRequest,
            updatedAt: Date(timeIntervalSince1970: 1_000_000 - age)
        )
    }

    private func run(
        _ issue: Int,
        _ role: AgentRole,
        _ state: RunState
    ) -> AgentRun {
        AgentRun(
            id: UUID(),
            repositoryID: repo.id,
            issueNumber: issue,
            role: role,
            model: .sonnet,
            state: state,
            sessionID: UUID(),
            attempt: 1,
            startedAt: Date(timeIntervalSince1970: 1_000_000),
            summary: ""
        )
    }

    private func question(
        _ issue: Int,
        kind: QuestionKind = .answer
    ) -> Question {
        Question(
            id: 500,
            repositoryID: repo.id,
            issueNumber: issue,
            role: .code,
            prompt: "Which one?",
            options: ["First", "Second"],
            kind: kind
        )
    }

    private func make(
        issues: [ProjectManager.Issue],
        runs: [AgentRun] = [],
        questions: [Question] = [],
        pullRequests: [PullRequest] = [],
        github: MockGitHubService? = nil,
        store: MockSettingsStore = MockSettingsStore()
    ) -> (DefaultBoardViewModel, Workspace, MockGitHubService) {
        let github = github ?? MockGitHubService(issues: [repo.id: issues])
        let workspace = Workspace(
            account: "me",
            repositories: [repo],
            issues: [repo.id: issues],
            pullRequests: [repo.id: pullRequests],
            runs: runs,
            questions: questions
        )
        let viewModel = DefaultBoardViewModel(
            workspace: workspace,
            repository: repo,
            github: github,
            settingsStore: store
        )
        return (viewModel, workspace, github)
    }

    private func card(
        _ viewModel: DefaultBoardViewModel,
        _ number: Int
    ) -> IssueCardContent? {
        viewModel.columns.flatMap(\.cards).first { $0.number == number }
    }

    @Test func columnsGroupIssuesByStatus() {
        let (viewModel, _, _) = make(issues: [
            issue(1, .backlog),
            issue(2, .todo),
            issue(3, .todo),
            issue(4, .inProgress),
            issue(5, .done),
            issue(6, .notPlanned)
        ])
        let columns = viewModel.columns
        #expect(columns.map(\.status) == IssueStatus.boardColumns)
        #expect(columns.map(\.count) == [1, 2, 1, 0, 1])
        #expect(columns[1].cards.map(\.number) == [2, 3])
        #expect(columns.map(\.showsAdd) == [true, true, false, false, false])
    }

    @Test func closedToggleAddsColumns() {
        let (viewModel, _, _) = make(issues: [
            issue(6, .notPlanned),
            issue(7, .duplicate)
        ])
        viewModel.showsClosed = true
        let columns = viewModel.columns
        #expect(columns.count == 7)
        #expect(columns[5].cards.map(\.number) == [6])
        #expect(columns[6].cards.map(\.number) == [7])
    }

    @Test func searchFiltersByTitleAndNumber() {
        let (viewModel, _, _) = make(issues: [
            issue(12, .backlog, title: "Autoscroll drifts"),
            issue(34, .todo, title: "Sort albums")
        ])
        viewModel.searchText = "scroll"
        #expect(viewModel.columns.flatMap(\.cards).map(\.number) == [12])
        viewModel.searchText = "#34"
        #expect(viewModel.columns.flatMap(\.cards).map(\.number) == [34])
        viewModel.searchText = ""
        #expect(viewModel.columns.flatMap(\.cards).count == 2)
    }

    @Test func dropsIntoAgentColumnsAreRefused() async {
        let (viewModel, workspace, github) = make(issues: [issue(1, .todo)])
        for status in [IssueStatus.inProgress, .inReview, .done] {
            let accepted = viewModel.drop(
                [viewModel.dragItem(for: 1)],
                on: status
            )
            #expect(!accepted)
            #expect(viewModel.errorMessage == viewModel.text.refusedDrop)
            viewModel.errorMessage = nil
        }
        #expect(workspace.issues[repo.id]?.first?.status == .todo)
        #expect(await github.calls.isEmpty)
    }

    @Test func dropIgnoresOtherRepositories() {
        let (viewModel, _, _) = make(issues: [issue(1, .backlog)])
        let foreign = IssueDragItem(repositoryID: "x/y", number: 1)
        #expect(!viewModel.drop([foreign], on: .todo))
        #expect(viewModel.errorMessage == nil)
    }

    @Test func movingToTodoCallsSetStatus() async {
        let (viewModel, workspace, github) = make(issues: [issue(1, .backlog)])
        await viewModel.move(1, to: .todo)
        #expect(workspace.issues[repo.id]?.first?.status == .todo)
        #expect(await github.calls.contains("setStatus o/r#1 todo"))
        #expect(viewModel.errorMessage == nil)
    }

    @Test func failedMoveRollsBackAndReports() async {
        let (viewModel, workspace, github) = make(issues: [issue(1, .backlog)])
        await github.setError(.offline)
        await viewModel.move(1, to: .todo)
        #expect(workspace.issues[repo.id]?.first?.status == .backlog)
        #expect(
            viewModel.errorMessage == GitHubError.offline.errorDescription
        )
    }

    @Test func footerPriorityIsNeedsThenRoleThenNote() {
        let (viewModel, _, _) = make(
            issues: [
                issue(1, .inProgress),
                issue(2, .inProgress),
                issue(3, .todo),
                issue(4, .todo),
                issue(5, .backlog),
                issue(6, .inReview, pullRequest: 60),
                issue(7, .done, pullRequest: 61)
            ],
            runs: [run(1, .code, .running), run(2, .test, .running)],
            questions: [question(1)],
            pullRequests: [
                PullRequest(
                    number: 60,
                    nodeID: "p",
                    repositoryID: repo.id,
                    title: "t",
                    headBranch: "b",
                    headSHA: "s",
                    isDraft: false,
                    state: .open,
                    checks: .passing,
                    changedFiles: []
                )
            ]
        )
        #expect(card(viewModel, 1)?.footer == .needs(viewModel.text.needsYou))
        #expect(card(viewModel, 2)?.footer == .role(.test, running: true))
        #expect(card(viewModel, 3)?.footer == .note(viewModel.text.nextUp))
        #expect(card(viewModel, 4)?.footer == .note(viewModel.text.queued))
        #expect(
            card(viewModel, 5)?.footer == .note(viewModel.text.filedByYou)
        )
        #expect(
            card(viewModel, 6)?.footer == .note(viewModel.text.checksPassed)
        )
        #expect(
            card(viewModel, 7)?.footer == .note(viewModel.text.mergedByYou)
        )
        #expect(card(viewModel, 6)?.pullRequest?.checks == .passing)
    }

    @Test func answerPostsCommentAndRemovesBlockedLabel() async {
        let (viewModel, workspace, github) = make(
            issues: [issue(1, .inProgress, labels: ["blocked"])],
            questions: [question(1)]
        )
        viewModel.select(1)
        viewModel.answerSelection = "Second"
        await viewModel.sendAnswer()
        let calls = await github.calls
        #expect(calls.contains("postComment o/r#1"))
        #expect(calls.contains("removeLabel o/r#1 blocked"))
        let comments = await github.commentLists[repo.id]?[1]
        #expect(comments?.first?.body == "Second")
        #expect(workspace.issues[repo.id]?.first?.isBlocked == false)
        #expect(workspace.questions.isEmpty)
        #expect(viewModel.errorMessage == nil)
    }

    @Test func answerDefaultsToFirstOption() async {
        let (viewModel, _, github) = make(
            issues: [issue(1, .inProgress)],
            questions: [question(1)]
        )
        viewModel.select(1)
        await viewModel.sendAnswer()
        #expect(await github.commentLists[repo.id]?[1]?.first?.body == "First")
    }

    @Test func approvalIsStoredInApprovedChanges() async {
        let store = MockSettingsStore()
        let (viewModel, workspace, _) = make(
            issues: [issue(1, .inReview)],
            questions: [question(1, kind: .approval(prNumber: 7, sha: "abc"))],
            store: store
        )
        viewModel.select(1)
        await viewModel.approve()
        let saved = await store.settings.settings(for: repo.id)
        #expect(saved.approvedChanges == ["7@abc"])
        #expect(
            workspace.settings.settings(for: repo.id).approvedChanges
                == ["7@abc"]
        )
        #expect(workspace.questions.isEmpty)
    }

    @Test func rejectRemovesApproval() async {
        let store = MockSettingsStore(
            settings: AppSettings(
                repositories: [
                    RepositorySettings(
                        repositoryID: repo.id,
                        approvedChanges: ["7@abc"]
                    )
                ]
            )
        )
        let (viewModel, workspace, _) = make(
            issues: [issue(1, .inReview)],
            questions: [question(1, kind: .approval(prNumber: 7, sha: "abc"))],
            store: store
        )
        workspace.settings = await store.settings
        viewModel.select(1)
        await viewModel.reject()
        let saved = await store.settings.settings(for: repo.id)
        #expect(saved.approvedChanges.isEmpty)
    }

    @Test func newIssueIsCreatedAndMovedToTarget() async {
        let (viewModel, workspace, github) = make(issues: [])
        viewModel.beginNewIssue(in: .todo)
        #expect(!viewModel.canCreateIssue)
        viewModel.draftTitle = "  New thing  "
        viewModel.draftBody = "Body"
        await viewModel.submitNewIssue()
        let created = workspace.issues[repo.id]?.first
        #expect(created?.title == "New thing")
        #expect(created?.status == .todo)
        #expect(!viewModel.isNewIssuePresented)
        let calls = await github.calls
        #expect(calls.contains("createIssue o/r"))
        #expect(calls.contains("setStatus o/r#1 todo"))
    }
}
