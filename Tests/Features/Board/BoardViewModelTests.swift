import Foundation
import SwiftUI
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
        body: String = "",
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
            body: body,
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

    private func make(
        issues: [ProjectManager.Issue],
        runs: [AgentRun] = [],
        pullRequests: [PullRequest] = [],
        github: MockGitHubService? = nil,
        store: MockSettingsStore = MockSettingsStore(),
        sync: MockIssueSyncService? = nil
    ) -> (DefaultBoardViewModel, Workspace, MockGitHubService) {
        let github = github ?? MockGitHubService(issues: [repo.id: issues])
        let workspace = Workspace(
            account: "me",
            repositories: [repo],
            issues: [repo.id: issues],
            pullRequests: [repo.id: pullRequests],
            runs: runs
        )
        let viewModel = DefaultBoardViewModel(
            workspace: workspace,
            repository: repo,
            github: github,
            settingsStore: store,
            sync: sync ?? MockIssueSyncService(),
            runner: MockAgentRunner()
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

    @Test func deselectClearsSelectionAndClosesInspector() {
        let (viewModel, _, _) = make(issues: [issue(1, .backlog)])
        viewModel.select(1)
        viewModel.commentDraft = "draft"
        #expect(viewModel.isInspectorPresented)
        viewModel.deselect()
        #expect(viewModel.selectedIssueNumber == nil)
        #expect(!viewModel.isInspectorPresented)
        #expect(viewModel.commentDraft.isEmpty)
    }

    @Test func refreshForcesASyncOfTheRepository() async {
        let sync = MockIssueSyncService()
        let (viewModel, _, _) = make(issues: [], sync: sync)
        await viewModel.refresh()
        #expect(sync.refreshes.map(\.0) == [repo.id])
        #expect(sync.refreshes.map(\.1) == [true])
        #expect(!viewModel.isRefreshing)
    }

    @Test func refreshIsBusyAndNotReentrant() async {
        let sync = MockIssueSyncService()
        var held: CheckedContinuation<Void, Never>?
        sync.gate = { await withCheckedContinuation { held = $0 } }
        let (viewModel, _, _) = make(issues: [], sync: sync)
        let first = Task { await viewModel.refresh() }
        for _ in 0..<1000 where held == nil {
            await Task.yield()
        }
        #expect(viewModel.isRefreshing)
        // A second sync would replace the continuation and hang the first.
        sync.gate = nil
        await viewModel.refresh()
        #expect(sync.refreshes.count == 1)
        #expect(viewModel.isRefreshing)
        held?.resume()
        await first.value
        #expect(!viewModel.isRefreshing)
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
            issue(12, .backlog, title: "Cursor jumps"),
            issue(34, .todo, title: "Sort notes")
        ])
        viewModel.searchText = "cursor"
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

    @Test func enteringAndActiveDragsTargetTheColumn() {
        let (viewModel, _, _) = make(issues: [])
        viewModel.dropSessionChanged(.entering, over: .todo)
        #expect(viewModel.dropTarget == .todo)
        viewModel.dropSessionChanged(.active, over: .backlog)
        #expect(viewModel.dropTarget == .backlog)
    }

    @Test func leavingOrFinishingADragClearsTheTarget() {
        let (viewModel, _, _) = make(issues: [])
        let phases: [DropSession.Phase] = [
            .exiting, .ended(.move), .dataTransferCompleted,
        ]
        for phase in phases {
            viewModel.dropSessionChanged(.entering, over: .todo)
            #expect(viewModel.dropTarget == .todo)
            viewModel.dropSessionChanged(phase, over: .todo)
            #expect(viewModel.dropTarget == nil)
        }
    }

    @Test func lateExitKeepsTheNewColumnTargeted() {
        let (viewModel, _, _) = make(issues: [])
        viewModel.dropSessionChanged(.entering, over: .backlog)
        viewModel.dropSessionChanged(.entering, over: .todo)
        viewModel.dropSessionChanged(.exiting, over: .backlog)
        #expect(viewModel.dropTarget == .todo)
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

    @Test func agentFiledBacklogIssueShowsTheAgent() {
        let stamped = AgentMarker(role: .triage, runID: UUID())
            .stamp("Text\n\nFiled by Triage from #3")
        let (viewModel, _, _) = make(
            issues: [
                issue(1, .backlog, body: stamped),
                issue(2, .backlog, body: "plain")
            ]
        )
        #expect(
            card(viewModel, 1)?.footer
                == .note(viewModel.text.filedBy(.triage))
        )
        #expect(
            card(viewModel, 2)?.footer == .note(viewModel.text.filedByYou)
        )
    }
  
    @Test func blockedIssueShowsNeedsOnlyWhileAnAgentCommentIsLast() {
        let (viewModel, workspace, _) = make(
            issues: [issue(1, .inProgress, labels: ["blocked"])]
        )
        func comment(_ id: Int, _ body: String) -> ProjectManager.Comment {
            ProjectManager.Comment(
                id: id,
                issueNumber: 1,
                author: "me",
                body: body,
                createdAt: Date(timeIntervalSince1970: TimeInterval(id))
            )
        }
        workspace.comments[repo.id] = [
            1: [comment(1, "🤖 Question?"), comment(2, "Answer")]
        ]
        #expect(card(viewModel, 1)?.footer != .needs(viewModel.text.needsYou))
        workspace.comments[repo.id] = [1: [comment(3, "🤖 Again?")]]
        #expect(card(viewModel, 1)?.footer == .needs(viewModel.text.needsYou))
    }

    @Test func footerPriorityIsNeedsThenRoleThenNote() {
        let (viewModel, _, _) = make(
            issues: [
                issue(1, .inProgress, labels: ["blocked"]),
                issue(2, .inProgress),
                issue(3, .todo),
                issue(4, .todo),
                issue(5, .backlog),
                issue(6, .inReview, pullRequest: 60),
                issue(7, .done, pullRequest: 61)
            ],
            runs: [run(1, .code, .running), run(2, .test, .running)],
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
                    checks: .passing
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

    @Test func inspectorOfABlockedIssueStillShowsItsComments() {
        let (viewModel, _, _) = make(
            issues: [issue(1, .inProgress, labels: ["blocked"])]
        )
        viewModel.select(1)
        #expect(viewModel.inspector?.number == 1)
        #expect(card(viewModel, 1)?.footer == .needs(viewModel.text.needsYou))
    }

    // MARK: Description and comments

    private func comment(
        _ id: Int,
        _ body: String,
        at seconds: TimeInterval
    ) -> ProjectManager.Comment {
        ProjectManager.Comment(
            id: id,
            issueNumber: 1,
            author: "me",
            body: body,
            createdAt: Date(timeIntervalSince1970: seconds)
        )
    }

    @Test func inspectorShowsDescriptionAndCommentsInOrder() {
        let marker = AgentMarker(role: .code, runID: UUID())
        let (viewModel, workspace, _) = make(
            issues: [issue(1, .todo, body: "Some **bold** text")]
        )
        workspace.comments[repo.id] = [
            1: [
                comment(2, marker.stamp("Working on it"), at: 200),
                comment(1, "First", at: 100)
            ]
        ]
        viewModel.select(1)
        let content = viewModel.inspector
        #expect(content?.body != nil)
        #expect(content?.comments.map(\.id) == [1, 2])
        let agent = content?.comments.last
        #expect(agent?.agentRole == .code)
        let text = agent?.body.map(Self.plainText).joined() ?? ""
        #expect(text.contains("Working on it"))
        #expect(!text.contains("pm:agent"))
        #expect(content?.comments.first?.agentRole == nil)
    }

    private static func plainText(_ block: MarkdownBlock) -> String {
        switch block {
        case .heading(_, let text), .paragraph(let text), .quote(let text),
            .listItem(_, _, let text):
            String(text.characters)
        case .code(let code): code
        case .rule: ""
        }
    }

    @Test func isLoadingUntilSyncedOrIssuesArrive() {
        let (viewModel, workspace, _) = make(issues: [])
        #expect(viewModel.isLoading)
        workspace.syncedRepositories.insert(repo.id)
        #expect(!viewModel.isLoading)
        workspace.syncedRepositories = []
        workspace.issues[repo.id] = [issue(1, .todo)]
        #expect(!viewModel.isLoading)
    }

    @Test func loadErrorShowsTheSyncMessage() {
        let (viewModel, workspace, _) = make(issues: [])
        #expect(viewModel.loadError == nil)
        workspace.syncErrors[repo.id] = "Offline"
        #expect(viewModel.loadError?.contains("Offline") == true)
    }

    @Test func emptyBodyHasNoDescription() {
        let (viewModel, _, _) = make(
            issues: [issue(1, .todo, body: "  \n ")]
        )
        viewModel.select(1)
        #expect(viewModel.inspector?.body == nil)
    }

    @Test func postCommentAppendsAndClearsDraft() async {
        let (viewModel, workspace, github) = make(issues: [issue(1, .todo)])
        viewModel.select(1)
        viewModel.commentDraft = "  Hello  "
        #expect(viewModel.canPostComment)
        await viewModel.postComment()
        #expect(await github.calls.contains("postComment o/r#1"))
        #expect(workspace.comments[repo.id]?[1]?.first?.body == "Hello")
        #expect(viewModel.commentDraft.isEmpty)
        #expect(!viewModel.isPostingComment)
        #expect(viewModel.errorMessage == nil)
    }

    @Test func blankDraftCannotBePosted() async {
        let (viewModel, _, github) = make(issues: [issue(1, .todo)])
        viewModel.select(1)
        viewModel.commentDraft = " \n "
        #expect(!viewModel.canPostComment)
        await viewModel.postComment()
        #expect(await github.calls.isEmpty)
    }

    @Test func failedCommentKeepsDraftAndShowsError() async {
        let (viewModel, workspace, github) = make(issues: [issue(1, .todo)])
        await github.setError(.offline)
        viewModel.select(1)
        viewModel.commentDraft = "Hello"
        await viewModel.postComment()
        #expect(viewModel.commentDraft == "Hello")
        #expect(viewModel.errorMessage == viewModel.text.commentFailed)
        #expect(workspace.comments[repo.id]?[1] == nil)
        #expect(!viewModel.isPostingComment)
    }

    @Test func selectingAnotherIssueClearsDraft() {
        let (viewModel, _, _) = make(
            issues: [issue(1, .todo), issue(2, .todo)]
        )
        viewModel.select(1)
        viewModel.commentDraft = "Draft"
        viewModel.select(1)
        #expect(viewModel.commentDraft == "Draft")
        viewModel.select(2)
        #expect(viewModel.commentDraft.isEmpty)
    }
}
