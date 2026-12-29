import Foundation
import Testing
@testable import ProjectManager

@MainActor
struct WorkspaceTests {
    private let repo = "o/r"

    private func issue(
        _ number: Int,
        status: IssueStatus = .inProgress,
        labels: [String] = [],
        age: TimeInterval = 0,
        in repositoryID: String? = nil
    ) -> ProjectManager.Issue {
        ProjectManager.Issue(
            number: number,
            nodeID: "n\(number)",
            repositoryID: repositoryID ?? repo,
            title: "t",
            body: "",
            author: "me",
            status: status,
            labels: labels,
            assignees: [],
            pullRequestNumber: nil,
            updatedAt: Date(timeIntervalSince1970: 1_000_000 - age)
        )
    }

    private func run(
        _ role: AgentRole,
        _ state: RunState,
        issue: Int,
        at seconds: TimeInterval
    ) -> AgentRun {
        AgentRun(
            id: UUID(),
            repositoryID: repo,
            issueNumber: issue,
            role: role,
            model: .sonnet,
            state: state,
            sessionID: UUID(),
            attempt: 1,
            startedAt: Date(timeIntervalSince1970: seconds),
            endedAt: nil,
            worktreePath: nil,
            branch: nil,
            summary: ""
        )
    }

    @Test func progressFromLatestRunPerStage() {
        let item = issue(1, labels: ["ready"])
        let workspace = Workspace(
            runs: [
                run(.triage, .succeeded, issue: 1, at: 1),
                run(.code, .succeeded, issue: 1, at: 2),
                run(.build, .failed, issue: 1, at: 3),
                run(.test, .running, issue: 1, at: 4)
            ]
        )
        let progress = workspace.progress(for: item)
        #expect(progress.state(of: .triage) == .done)
        #expect(progress.state(of: .code) == .done)
        #expect(progress.state(of: .build) == .failed)
        #expect(progress.state(of: .test) == .running)
    }

    @Test func buildAndTestProgressComeFromTheCodeRunsMarkers() {
        let code = run(.code, .running, issue: 1, at: 1)
        let entry = LogEntry(
            id: 0,
            date: nil,
            kind: .assistant,
            text: "PM-STAGE: build passed\nPM-STAGE: test running"
        )
        let workspace = Workspace(
            runs: [code],
            logs: [code.sessionID: [entry]]
        )
        let progress = workspace.progress(for: issue(1))
        #expect(progress.state(of: .build) == .done)
        #expect(progress.state(of: .test) == .running)
    }

    @Test func blockedIssueBlocksLatestStage() {
        let item = issue(1, labels: ["ready", "blocked"])
        let workspace = Workspace(
            runs: [
                run(.triage, .succeeded, issue: 1, at: 1),
                run(.build, .failed, issue: 1, at: 2),
                run(.code, .succeeded, issue: 1, at: 3)
            ]
        )
        let progress = workspace.progress(for: item)
        #expect(progress.state(of: .code) == .blocked)
        #expect(progress.state(of: .build) == .failed)
    }

    @Test func readyWithoutRunsHasTriageDone() {
        let workspace = Workspace()
        let progress = workspace.progress(
            for: issue(1, status: .todo, labels: ["ready"])
        )
        #expect(progress.state(of: .triage) == .done)
        #expect(progress.state(of: .code) == .pending)
    }

    @Test func inReviewIsAllDone() {
        let workspace = Workspace()
        let progress = workspace.progress(for: issue(1, status: .inReview))
        #expect(AgentRole.stages.allSatisfy { progress.state(of: $0) == .done })
    }

    @Test func issuesFilterAndSort() {
        let workspace = Workspace(
            issues: [
                repo: [
                    issue(1, status: .todo, age: 0),
                    issue(2, status: .todo, age: 500),
                    issue(3, status: .backlog, age: 100),
                    issue(4, status: .backlog, age: 10)
                ]
            ]
        )
        #expect(
            workspace.issues(in: repo, status: .todo).map(\.number) == [2, 1]
        )
        #expect(
            workspace.issues(in: repo, status: .backlog).map(\.number)
                == [4, 3]
        )
        #expect(workspace.issues(in: repo, status: .done).isEmpty)

        workspace.settings.repositories = [
            RepositorySettings(repositoryID: repo, queueOrder: [1, 2])
        ]
        #expect(
            workspace.issues(in: repo, status: .todo).map(\.number) == [1, 2]
        )
    }

    @Test func demoDataHasBlockedIssuesAndActiveRuns() {
        let workspace = DemoData.workspace()
        #expect(workspace.needsYouCount > 0)
        #expect(
            !workspace.issuesNeedingYou(in: DemoData.fieldnote.id).isEmpty
        )
        #expect(workspace.activeRuns(in: DemoData.fieldnote.id).count == 3)
    }

    // MARK: Blocked

    private func repository(_ id: String) -> Repository {
        Repository(
            id: id,
            owner: "o",
            name: id,
            isPrivate: false,
            defaultBranch: "main"
        )
    }

    @Test func blockedIssuesAreOpenIssuesWithTheLabel() {
        let workspace = Workspace(
            repositories: [repository(repo)],
            issues: [
                repo: [
                    issue(1, labels: ["blocked"]),
                    issue(2, labels: ["ready"]),
                    issue(3, status: .done, labels: ["blocked"]),
                    issue(4, status: .todo, labels: ["blocked", "ready"])
                ]
            ]
        )
        #expect(workspace.issuesNeedingYou(in: repo).map(\.number) == [1, 4])
        #expect(workspace.issuesNeedingYou(in: "other").isEmpty)
    }

    @Test func needsYouCountSumsAllRepositories() {
        let other = "o/other"
        let second = issue(9, labels: ["blocked"], in: other)
        let workspace = Workspace(
            repositories: [repository(repo), repository(other)],
            issues: [
                repo: [issue(1, labels: ["blocked"]), issue(2)],
                other: [second]
            ]
        )
        #expect(workspace.needsYouCount == 2)
        #expect(Workspace().needsYouCount == 0)
    }

    private func needsYouWorkspace(
        _ issue: ProjectManager.Issue,
        comments: [ProjectManager.Comment]
    ) -> Workspace {
        Workspace(
            repositories: [repository(repo)],
            issues: [repo: [issue]],
            comments: [repo: [issue.number: comments]]
        )
    }

    private func comment(
        _ id: Int,
        _ body: String
    ) -> ProjectManager.Comment {
        ProjectManager.Comment(
            id: id,
            issueNumber: 1,
            author: "me",
            body: body,
            createdAt: Date(timeIntervalSince1970: TimeInterval(id))
        )
    }

    @Test func needsYouWhenBlockedWithoutComments() {
        let blocked = issue(1, labels: ["blocked"])
        let workspace = needsYouWorkspace(blocked, comments: [])
        #expect(workspace.needsYou(blocked))
    }

    @Test func needsYouWhenLatestCommentIsFromAnAgent() {
        let blocked = issue(1, labels: ["blocked"])
        let marker = AgentMarker(role: .code, runID: UUID())
        let workspace = needsYouWorkspace(
            blocked,
            comments: [comment(1, "Hi"), comment(2, "🤖 Question?")]
        )
        #expect(workspace.needsYou(blocked))
        let stamped = needsYouWorkspace(
            blocked,
            comments: [comment(1, "Hi"), comment(2, marker.stamp("Done"))]
        )
        #expect(stamped.needsYou(blocked))
    }

    @Test func doesNotNeedYouWhenLatestCommentIsHuman() {
        let blocked = issue(1, labels: ["blocked"])
        let workspace = needsYouWorkspace(
            blocked,
            comments: [comment(1, "🤖 Question?"), comment(2, "Answer")]
        )
        #expect(!workspace.needsYou(blocked))
        #expect(workspace.issuesNeedingYou(in: repo).isEmpty)
        #expect(workspace.needsYouCount == 0)
    }

    @Test func doesNotNeedYouWhenNotBlockedOrClosed() {
        let plain = issue(1, labels: ["ready"])
        #expect(!needsYouWorkspace(plain, comments: []).needsYou(plain))
        let closed = issue(1, status: .done, labels: ["blocked"])
        #expect(!needsYouWorkspace(closed, comments: []).needsYou(closed))
    }

    // MARK: Usage limit

    private func usageWorkspace(
        session: Int,
        week: Int? = nil,
        limit: Int = 80,
        overrideUntil: Date? = nil
    ) -> Workspace {
        let workspace = Workspace(
            settings: AppSettings(
                usageLimitPercent: limit,
                usageOverrideUntil: overrideUntil
            )
        )
        workspace.usage = ClaudeUsage(
            session: UsageWindow(percent: session),
            week: week.map { UsageWindow(percent: $0) }
        )
        return workspace
    }

    @Test func belowTheUsageLimitDoesNotBlock() {
        #expect(!usageWorkspace(session: 79).isOverUsageLimit)
    }

    @Test func atTheUsageLimitBlocks() {
        #expect(usageWorkspace(session: 80).isOverUsageLimit)
    }

    @Test func aboveTheUsageLimitBlocks() {
        #expect(usageWorkspace(session: 95).isOverUsageLimit)
    }

    @Test func theWeekCanDecideTheUsageLimit() {
        #expect(usageWorkspace(session: 10, week: 90).isOverUsageLimit)
    }

    @Test func anActiveOverrideSuppressesTheUsageLimit() {
        let workspace = usageWorkspace(
            session: 95,
            overrideUntil: Date.now.addingTimeInterval(3_600)
        )
        #expect(workspace.isUsageOverrideActive())
        #expect(!workspace.isOverUsageLimit)
    }

    @Test func anOverrideWithoutAResetDateStaysActive() {
        let workspace = usageWorkspace(
            session: 95,
            overrideUntil: .distantFuture
        )
        #expect(!workspace.isOverUsageLimit)
    }

    @Test func anExpiredOverrideDoesNotSuppressTheUsageLimit() {
        let workspace = usageWorkspace(
            session: 95,
            overrideUntil: Date.now.addingTimeInterval(-60)
        )
        #expect(!workspace.isUsageOverrideActive())
        #expect(workspace.isOverUsageLimit)
    }

    @Test func unknownUsageDoesNotBlock() {
        #expect(!Workspace().isOverUsageLimit)
    }
}
