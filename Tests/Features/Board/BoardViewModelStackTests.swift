import Foundation
import Testing
@testable import ProjectManager

@MainActor
struct BoardViewModelStackTests {
    private let repo = Repository(
        id: "o/r",
        owner: "o",
        name: "r",
        isPrivate: false,
        defaultBranch: "main"
    )

    private func issue(
        _ number: Int,
        _ status: IssueStatus = .todo
    ) -> ProjectManager.Issue {
        ProjectManager.Issue(
            number: number,
            nodeID: "n\(number)",
            repositoryID: repo.id,
            title: "Title \(number)",
            body: "",
            author: "me",
            status: status,
            labels: [],
            assignees: [],
            updatedAt: Date(timeIntervalSince1970: 1_000_000 + Double(number))
        )
    }

    private func make(
        issues: [ProjectManager.Issue]? = nil,
        stacks: [IssueStack]? = nil
    ) -> (DefaultBoardViewModel, Workspace, MockGitHubService) {
        let issues = issues ?? [issue(1), issue(2), issue(3)]
        let github = MockGitHubService(issues: [repo.id: issues])
        let workspace = Workspace(
            account: "me",
            repositories: [repo],
            issues: [repo.id: issues]
        )
        if let stacks {
            var settings = workspace.settings
            var repositorySettings = settings.settings(for: repo.id)
            repositorySettings.stacks = stacks
            settings.repositories = [repositorySettings]
            workspace.settings = settings
        }
        let viewModel = DefaultBoardViewModel(
            workspace: workspace,
            repository: repo,
            github: github,
            settingsStore: MockSettingsStore(),
            sync: MockIssueSyncService(),
            runner: MockAgentRunner()
        )
        return (viewModel, workspace, github)
    }

    private func stacks(_ workspace: Workspace) -> [IssueStack] {
        workspace.settings(for: repo.id).stacks ?? []
    }

    private func todoCards(_ viewModel: DefaultBoardViewModel)
        -> [IssueCardContent]
    {
        viewModel.columns.first { $0.status == .todo }?.cards ?? []
    }

    @Test func togglingChecksAndUnchecksACard() {
        let (viewModel, _, _) = make()
        viewModel.toggleChecked(1)
        #expect(viewModel.checkedIssues == [1])
        #expect(todoCards(viewModel).first { $0.number == 1 }?.isChecked == true)
        viewModel.toggleChecked(1)
        #expect(viewModel.checkedIssues.isEmpty)
    }

    @Test func emptyOrBlankGroupNamesAreRejected() {
        let (viewModel, _, _) = make()
        viewModel.beginNewGroup(for: 1)
        #expect(viewModel.isNewGroupPresented)
        #expect(!viewModel.canCreateGroup)
        viewModel.groupNameDraft = "   "
        #expect(!viewModel.canCreateGroup)
        viewModel.groupNameDraft = String(repeating: "a", count: 45)
        #expect(!viewModel.canCreateGroup)
        viewModel.groupNameDraft = "auth"
        #expect(viewModel.canCreateGroup)
    }

    @Test func newGroupStacksTheCheckedCardsAndLabelsThem() async {
        let (viewModel, workspace, github) = make()
        viewModel.toggleChecked(3)
        viewModel.toggleChecked(1)
        viewModel.beginNewGroup(for: 3)
        viewModel.groupNameDraft = " auth "
        await viewModel.submitNewGroup()
        let stack = stacks(workspace).first
        #expect(stack?.name == "auth")
        // Queue order: oldest update first.
        #expect(stack?.issues == [1, 3])
        #expect(!viewModel.isNewGroupPresented)
        #expect(viewModel.checkedIssues.isEmpty)
        let calls = await github.calls
        #expect(calls.contains("addLabel o/r#1 stack:auth"))
        #expect(calls.contains("addLabel o/r#3 stack:auth"))
    }

    @Test func duplicateGroupNameIsRefused() async {
        let (viewModel, workspace, _) = make(
            stacks: [IssueStack(name: "Auth", issues: [1])]
        )
        viewModel.beginNewGroup(for: 2)
        viewModel.groupNameDraft = "auth"
        await viewModel.submitNewGroup()
        #expect(viewModel.errorMessage == viewModel.text.groupExists)
        #expect(stacks(workspace).count == 1)
    }

    @Test func addToGroupAppendsAndLabels() async {
        let stack = IssueStack(name: "auth", issues: [1])
        let (viewModel, workspace, github) = make(stacks: [stack])
        await viewModel.addToGroup(stack.id, issue: 2)
        #expect(stacks(workspace).first?.issues == [1, 2])
        #expect(await github.calls.contains("addLabel o/r#2 stack:auth"))
    }

    @Test func addingToAnotherGroupLeavesTheOldOne() async {
        let old = IssueStack(name: "old", issues: [1, 2])
        let new = IssueStack(name: "new", issues: [3])
        let (viewModel, workspace, github) = make(stacks: [old, new])
        await viewModel.addToGroup(new.id, issue: 2)
        let result = stacks(workspace)
        #expect(result.first { $0.name == "old" }?.issues == [1])
        #expect(result.first { $0.name == "new" }?.issues == [3, 2])
        #expect(await github.calls.contains("removeLabel o/r#2 stack:old"))
    }

    @Test func removeFromGroupTakesEverythingAboveIt() async {
        let stack = IssueStack(name: "auth", issues: [1, 2, 3])
        let (viewModel, workspace, github) = make(stacks: [stack])
        await viewModel.removeFromGroup(2)
        #expect(stacks(workspace).first?.issues == [1])
        let calls = await github.calls
        #expect(calls.contains("removeLabel o/r#2 stack:auth"))
        #expect(calls.contains("removeLabel o/r#3 stack:auth"))
        #expect(!calls.contains("removeLabel o/r#1 stack:auth"))
    }

    @Test func removingTheRootDeletesTheEmptyGroup() async {
        let stack = IssueStack(name: "auth", issues: [1])
        let (viewModel, workspace, _) = make(stacks: [stack])
        await viewModel.removeFromGroup(1)
        #expect(stacks(workspace).isEmpty)
    }

    @Test func deleteGroupRemovesAllLabels() async {
        let stack = IssueStack(name: "auth", issues: [1, 2])
        let (viewModel, workspace, github) = make(stacks: [stack])
        await viewModel.deleteGroup(stack.id)
        #expect(stacks(workspace).isEmpty)
        let calls = await github.calls
        #expect(calls.contains("removeLabel o/r#1 stack:auth"))
        #expect(calls.contains("removeLabel o/r#2 stack:auth"))
    }

    @Test func cardsShowTheHeaderOnceAndTheChipOnEach() {
        let stack = IssueStack(name: "auth", issues: [1, 2])
        let (viewModel, _, _) = make(stacks: [stack])
        let cards = todoCards(viewModel)
        #expect(cards.map(\.number) == [1, 2, 3])
        #expect(cards[0].stack?.header == "auth · 2 issues")
        #expect(cards[1].stack?.header == nil)
        #expect(cards[0].stack?.chip == "auth 1/2")
        #expect(cards[1].stack?.chip == "auth 2/2 · on #1")
        #expect(cards[2].stack == nil)
    }

    @Test func inspectorLinksParentAndChild() {
        let stack = IssueStack(name: "auth", issues: [1, 2, 3])
        let (viewModel, _, _) = make(stacks: [stack])
        viewModel.select(2)
        #expect(viewModel.inspector?.stackParent?.number == 1)
        #expect(viewModel.inspector?.stackChild?.number == 3)
    }

    @Test func aStartedGroupCannotBeReordered() {
        let stack = IssueStack(name: "auth", issues: [1, 2])
        let (viewModel, workspace, _) = make(
            issues: [issue(1, .inProgress), issue(2), issue(3)],
            stacks: [stack]
        )
        viewModel.moveInQueue(2, before: 3)
        #expect(viewModel.errorMessage == viewModel.text.stackStarted)
        #expect(workspace.settings(for: repo.id).queueOrder == nil)
    }

    @Test func aGroupThatHasNotStartedCanBeReordered() {
        let stack = IssueStack(name: "auth", issues: [1, 2])
        let (viewModel, workspace, _) = make(stacks: [stack])
        viewModel.moveInQueue(2, before: 1)
        #expect(viewModel.errorMessage == nil)
        #expect(workspace.settings(for: repo.id).queueOrder != nil)
    }
}
