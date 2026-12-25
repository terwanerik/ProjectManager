import Foundation
import Testing
@testable import ProjectManager

/// Holds each `issues` call until released.
private actor IssuesGate {
    public private(set) var entries = 0
    public private(set) var maxHeld = 0
    private var held: [CheckedContinuation<Void, Never>] = []
    private var observers: [(Int, CheckedContinuation<Void, Never>)] = []

    public func wait() async {
        await withCheckedContinuation { continuation in
            held.append(continuation)
            entries += 1
            maxHeld = max(maxHeld, held.count)
            for (count, observer) in observers where count <= entries {
                observer.resume()
            }
            observers.removeAll { $0.0 <= entries }
        }
    }

    /// Returns once `wait()` has been entered `count` times.
    public func waitForEntries(_ count: Int) async {
        guard entries < count else { return }
        await withCheckedContinuation { observers.append((count, $0)) }
    }

    public func release() {
        held.forEach { $0.resume() }
        held = []
    }
}

@MainActor
struct GitHubSyncTests {
    private let repo = DemoData.projectManager

    /// Holds the first caller until `open()`; later callers pass.
    private actor FirstCallGate {
        private var isOpen = false
        private var hasHeld = false
        private var waiter: CheckedContinuation<Void, Never>?

        func wait() async {
            guard !isOpen, !hasHeld else { return }
            hasHeld = true
            await withCheckedContinuation { waiter = $0 }
        }

        func open() {
            isOpen = true
            waiter?.resume()
            waiter = nil
        }
    }

    private func issue(_ number: Int) -> ProjectManager.Issue {
        ProjectManager.Issue(
            number: number,
            nodeID: "I_\(number)",
            repositoryID: repo.id,
            title: "t",
            body: "",
            author: "me",
            status: .todo,
            labels: [],
            assignees: [],
            updatedAt: Date(timeIntervalSince1970: 1000)
        )
    }

    @Test func refreshWritesWorkspaceAndGoesOnline() async {
        let github = MockGitHubService(
            issues: [repo.id: [issue(1), issue(2)]],
            comments: [repo.id: [1: [
                Comment(
                    id: 1,
                    issueNumber: 1,
                    author: "me",
                    body: "hi",
                    createdAt: Date()
                )
            ]]],
            collaborators: [repo.id: ["me", "you"]]
        )
        let workspace = Workspace(connection: .offline)
        let sync = GitHubSync(workspace: workspace, github: github)
        await sync.refresh(repo)
        #expect(workspace.connection == .online)
        #expect(workspace.issues[repo.id]?.count == 2)
        #expect(workspace.comments[repo.id]?[1]?.count == 1)
        #expect(sync.collaborators(for: repo.id) == ["me", "you"])
    }

    @Test func repositoryIsSyncedOnlyAfterASuccessfulRefresh() async {
        let github = MockGitHubService(issues: [repo.id: [issue(1)]])
        let workspace = Workspace()
        let sync = GitHubSync(workspace: workspace, github: github)
        await github.setCommentsError(.offline)
        await sync.refresh(repo)
        #expect(!workspace.syncedRepositories.contains(repo.id))
        await github.setCommentsError(nil)
        await sync.refresh(repo)
        #expect(workspace.syncedRepositories.contains(repo.id))
    }

    @Test func issuesAreVisibleWhenCommentsFail() async {
        let github = MockGitHubService(issues: [repo.id: [issue(1)]])
        let workspace = Workspace()
        let sync = GitHubSync(workspace: workspace, github: github)
        await github.setCommentsError(.offline)
        await sync.refresh(repo)
        #expect(workspace.issues[repo.id]?.count == 1)
        #expect(!workspace.syncedRepositories.contains(repo.id))
        await github.setCommentsError(nil)
        await sync.refresh(repo)
        let calls = await github.calls.filter { $0.hasPrefix("comments") }
        #expect(calls.count == 2)
    }

    @Test func syncErrorIsSetOnFailureAndClearedOnSuccess() async {
        let github = MockGitHubService(issues: [repo.id: [issue(1)]])
        let workspace = Workspace()
        let sync = GitHubSync(workspace: workspace, github: github)
        await github.setCommentsError(.offline)
        await sync.refresh(repo)
        #expect(workspace.syncErrors[repo.id] != nil)
        await github.setCommentsError(nil)
        await sync.refresh(repo)
        #expect(workspace.syncErrors[repo.id] == nil)
    }

    @Test func notModifiedKeepsIssuesAndSkipsComments() async {
        let github = MockGitHubService(issues: [repo.id: [issue(1)]])
        let workspace = Workspace()
        let sync = GitHubSync(workspace: workspace, github: github)
        await sync.refresh(repo)
        await github.setNotModified(true)
        await sync.refresh(repo)
        #expect(workspace.issues[repo.id]?.count == 1)
        let calls = await github.calls.filter { $0.hasPrefix("comments") }
        #expect(calls.count == 1)
    }

    @Test func failedCommentFetchIsRetriedOnNextPoll() async {
        let comment = Comment(
            id: 1,
            issueNumber: 1,
            author: "me",
            body: "hi",
            createdAt: Date()
        )
        let github = MockGitHubService(
            issues: [repo.id: [issue(1)]],
            comments: [repo.id: [1: [comment]]]
        )
        let workspace = Workspace()
        let sync = GitHubSync(workspace: workspace, github: github)
        await github.setCommentsError(.offline)
        await sync.refresh(repo)
        #expect(workspace.comments[repo.id]?[1] == nil)
        await github.setCommentsError(nil)
        await sync.refresh(repo)
        #expect(workspace.comments[repo.id]?[1] == [comment])
    }

    @Test func postedCommentSurvivesStaleFetchAndRetries() async {
        let old = Comment(
            id: 1,
            issueNumber: 1,
            author: "me",
            body: "old",
            createdAt: Date(timeIntervalSince1970: 100)
        )
        let posted = Comment(
            id: 2,
            issueNumber: 1,
            author: "me",
            body: "posted",
            createdAt: Date(timeIntervalSince1970: 200)
        )
        let github = MockGitHubService(
            issues: [repo.id: [issue(1)]],
            comments: [repo.id: [1: [old]]]
        )
        let workspace = Workspace()
        let sync = GitHubSync(workspace: workspace, github: github)
        await sync.refresh(repo)
        workspace.comments[repo.id]?[1]?.append(posted)
        var updated = issue(1)
        updated.updatedAt = Date(timeIntervalSince1970: 2000)
        await github.setIssues([updated], for: repo.id)
        await sync.refresh(repo)
        #expect(workspace.comments[repo.id]?[1] == [old, posted])
        await sync.refresh(repo)
        let calls = await github.calls.filter { $0.hasPrefix("comments") }
        #expect(calls.count == 3)
        await github.setComments([1: [old, posted]], for: repo.id)
        await sync.refresh(repo)
        #expect(workspace.comments[repo.id]?[1] == [old, posted])
        await sync.refresh(repo)
        let after = await github.calls.filter { $0.hasPrefix("comments") }
        #expect(after.count == 4)
    }

    @Test func localCommentOlderThanFetchedIsRemoved() async {
        let kept = Comment(
            id: 2,
            issueNumber: 1,
            author: "me",
            body: "kept",
            createdAt: Date(timeIntervalSince1970: 200)
        )
        let deleted = Comment(
            id: 1,
            issueNumber: 1,
            author: "me",
            body: "deleted",
            createdAt: Date(timeIntervalSince1970: 100)
        )
        let github = MockGitHubService(
            issues: [repo.id: [issue(1)]],
            comments: [repo.id: [1: [kept]]]
        )
        let workspace = Workspace()
        workspace.comments[repo.id] = [1: [deleted]]
        let sync = GitHubSync(workspace: workspace, github: github)
        await sync.refresh(repo)
        #expect(workspace.comments[repo.id]?[1] == [kept])
    }

    @Test func collaboratorsFetchedOncePerInterval() async {
        let github = MockGitHubService()
        let sync = GitHubSync(workspace: Workspace(), github: github)
        await sync.refresh(repo)
        await sync.refresh(repo)
        let calls = await github.calls.filter {
            $0.hasPrefix("collaborators")
        }
        #expect(calls.count == 1)
    }

    @Test func offlineAndRateLimitUpdateConnection() async {
        let github = MockGitHubService()
        let workspace = Workspace()
        let sync = GitHubSync(workspace: workspace, github: github)
        await github.setError(.offline)
        await sync.refresh(repo)
        #expect(workspace.connection == .offline)
        let until = Date(timeIntervalSince1970: 2_000_000_000)
        await github.setError(.rateLimited(until: until))
        await sync.refresh(repo)
        #expect(workspace.connection == .rateLimited(until: until))
    }

    @Test func forcedRefreshSendsNoETag() async {
        let github = MockGitHubService(issues: [repo.id: [issue(1)]])
        let sync = GitHubSync(workspace: Workspace(), github: github)
        await sync.refresh(repo)
        await sync.refresh(repo)
        await sync.refresh(repo, force: true)
        let etags = await github.issueETags
        #expect(etags == [nil, "mock-etag", nil])
    }

    @Test func forcedRefreshWaitsForTheRunningOne() async {
        let github = MockGitHubService(issues: [repo.id: [issue(1)]])
        let sync = GitHubSync(workspace: Workspace(), github: github)
        let gate = IssuesGate()
        await github.setIssuesGate { await gate.wait() }
        let first = Task { await sync.refresh(repo) }
        await gate.waitForEntries(1)
        let second = Task { await sync.refresh(repo, force: true) }
        // Lets the second refresh reach the running one.
        for _ in 0..<100 {
            await Task.yield()
        }
        let callsWhileHeld = await github.issueETags.count
        #expect(callsWhileHeld == 1)
        await gate.release()
        await gate.waitForEntries(2)
        await gate.release()
        await first.value
        await second.value
        let calls = await github.issueETags.count
        let maxHeld = await gate.maxHeld
        #expect(calls == 2)
        #expect(maxHeld == 1)
    }

    @Test func forcedRefreshSkipsCommentsOfUnchangedIssues() async {
        let github = MockGitHubService(issues: [repo.id: [issue(1)]])
        let sync = GitHubSync(workspace: Workspace(), github: github)
        await sync.refresh(repo)
        await sync.refresh(repo, force: true)
        let calls = await github.calls.filter { $0.hasPrefix("comments ") }
        #expect(calls.count == 1)
    }

    @Test func refreshLeavesRunsUntouched() async {
        let runs = DemoData.runs()
        let workspace = Workspace(runs: runs)
        let sync = GitHubSync(
            workspace: workspace,
            github: MockGitHubService()
        )
        await sync.refresh(repo)
        #expect(workspace.runs == runs)
    }

    @Test func failedAccountLoadIsRetried() async {
        let github = MockGitHubService()
        await github.setError(.offline)
        let workspace = Workspace()
        let sync = GitHubSync(workspace: workspace, github: github)
        await sync.refreshAccountIfNeeded()
        #expect(workspace.account == nil)
        await github.setError(nil)
        await sync.refreshAccountIfNeeded()
        #expect(workspace.account == "sam-rivera")
    }

    @Test func accountIsNotReloadedOnceSet() async {
        let github = MockGitHubService()
        let workspace = Workspace()
        workspace.account = "someone"
        let sync = GitHubSync(workspace: workspace, github: github)
        await sync.refreshAccountIfNeeded()
        #expect(await github.calls.isEmpty)
        #expect(workspace.account == "someone")
    }

    @Test func concurrentAccountLoadsFetchOnce() async {
        let gate = FirstCallGate()
        let github = MockGitHubService()
        await github.setCurrentUserGate { await gate.wait() }
        let workspace = Workspace()
        let sync = GitHubSync(workspace: workspace, github: github)
        let first = Task { await sync.refreshAccountIfNeeded() }
        for _ in 0..<200 {
            if await github.calls.contains("currentUser") { break }
            await Task.yield()
        }
        await sync.refreshAccountIfNeeded()
        await gate.open()
        await first.value
        #expect(await github.calls == ["currentUser"])
        #expect(workspace.account == "sam-rivera")
    }
}
