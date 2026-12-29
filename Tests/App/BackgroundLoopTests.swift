import Foundation
import Testing
@testable import ProjectManager

@MainActor
struct BackgroundLoopTests {
    private typealias F = PipelineFixtures

    private struct Rig {
        let loop: BackgroundLoop
        let workspace: Workspace
        let github: MockGitHubService
        let notifications: MockNotificationService
    }

    private let blockedIssue = F.issue(
        1,
        status: .inProgress,
        labels: [IssueLabel.blocked]
    )

    private actor SleepLog {
        private(set) var durations: [Duration] = []

        func record(_ duration: Duration) { durations.append(duration) }
    }

    private func waitForSleeps(_ count: Int, in log: SleepLog) async {
        for _ in 0..<200 {
            if await log.durations.count >= count { return }
            await Task.yield()
        }
    }

    private func rig(
        isPaused: Bool = false,
        repository: Repository = F.repository,
        issues: [ProjectManager.Issue] = [],
        sleep: @escaping @Sendable (Duration) async throws -> Void = { _ in
            try await Task.sleep(for: .seconds(3600))
        }
    ) -> Rig {
        let workspace = Workspace(
            repositories: [repository],
            isPaused: isPaused,
            syncedRepositories: [repository.id]
        )
        workspace.settings.repositories = F.settingsWithFolder(
            [
                RepositorySettings(repositoryID: repository.id)
            ],
            for: [repository.id]
        )
        let github = MockGitHubService(
            issues: [F.repository.id: issues],
            collaborators: [F.repository.id: ["me"]]
        )
        let notifications = MockNotificationService()
        let driver = PipelineDriver(
            workspace: workspace,
            github: github,
            runner: MockAgentRunner(),
            worktrees: MockWorktreeService(),
            runStore: MockRunStore(),
            paths: AppPaths(
                root: FileManager.default.temporaryDirectory.appending(
                    path: UUID().uuidString,
                    directoryHint: .isDirectory
                )
            ),
            writeSettings: { $0.appending(path: "settings.json") },
            engine: MockPipelineEngine()
        )
        let loop = BackgroundLoop(
            workspace: workspace,
            sync: GitHubSync(workspace: workspace, github: github),
            driver: driver,
            notifications: notifications,
            sleep: sleep
        )
        return Rig(
            loop: loop,
            workspace: workspace,
            github: github,
            notifications: notifications
        )
    }

    @Test func iterationTicksAndNotifies() async {
        let rig = rig(issues: [blockedIssue])
        await rig.loop.iterate(repositoryID: F.repository.id)
        #expect(rig.workspace.needsYouCount == 1)
        #expect(
            await rig.notifications.calls
                == ["notify \(F.repository.id)#1", "setBadge 1"]
        )
    }

    @Test func pausedSkipsTheTick() async {
        let rig = rig(isPaused: true)
        await rig.loop.iterate(repositoryID: F.repository.id)
        #expect(rig.workspace.needsYouCount == 0)
        #expect(await rig.notifications.calls == ["setBadge 0"])
    }

    @Test func placeholderRepositorySkipsTheTick() async {
        let placeholder = Repository(
            id: F.repository.id,
            owner: F.repository.owner,
            name: F.repository.name,
            isPrivate: false,
            defaultBranch: "main",
            isPlaceholder: true
        )
        let rig = rig(repository: placeholder)
        await rig.loop.iterate(repositoryID: placeholder.id)
        #expect(rig.workspace.needsYouCount == 0)
    }

    @Test func placeholderRepositoryIsRetriedSoon() async {
        let placeholder = Repository(
            id: F.repository.id,
            owner: F.repository.owner,
            name: F.repository.name,
            isPrivate: false,
            defaultBranch: "main",
            isPlaceholder: true
        )
        let log = SleepLog()
        let rig = rig(
            repository: placeholder,
            sleep: { duration in
                await log.record(duration)
                throw CancellationError()
            }
        )
        rig.loop.reconcile()
        await waitForSleeps(1, in: log)
        #expect(await log.durations.first == .seconds(5))
        rig.loop.stop()
    }

    @Test func wakeDuringSleepRunsTheNextPassNow() async {
        let log = SleepLog()
        let rig = rig(
            sleep: { duration in
                await log.record(duration)
                try await Task.sleep(for: .seconds(3600))
            }
        )
        rig.loop.reconcile()
        await waitForSleeps(1, in: log)
        rig.loop.wake(repositoryID: F.repository.id)
        await waitForSleeps(2, in: log)
        #expect(await log.durations.count == 2)
        rig.loop.stop()
    }

    @Test func wakeForUnknownRepositoryDoesNothing() async {
        let log = SleepLog()
        let rig = rig(sleep: { await log.record($0) })
        rig.loop.wake(repositoryID: "nobody/nothing")
        await Task.yield()
        #expect(await log.durations.isEmpty)
    }

    @Test func repositoryPauseSkipsTheTick() async {
        let rig = rig()
        rig.workspace.settings.repositories = [
            RepositorySettings(
                repositoryID: F.repository.id,
                isPaused: true,
                localPath: F.localPath
            )
        ]
        await rig.loop.iterate(repositoryID: F.repository.id)
        #expect(rig.workspace.needsYouCount == 0)
    }

    @Test func aBlockedIssueNotifiesOnce() async {
        let rig = rig(issues: [blockedIssue])
        await rig.loop.iterate(repositoryID: F.repository.id)
        await rig.loop.iterate(repositoryID: F.repository.id)
        let notifies = await rig.notifications.calls.filter {
            $0.hasPrefix("notify")
        }
        #expect(notifies.count == 1)
    }

    @Test func dockBadgeCountsBlockedIssues() async {
        let rig = rig(issues: [blockedIssue, F.issue(2, status: .todo)])
        await rig.loop.iterate(repositoryID: F.repository.id)
        #expect(await rig.notifications.badge == 1)
    }

    @Test func blockingAgainAfterUnblockingNotifiesAgain() async throws {
        let rig = rig(issues: [blockedIssue])
        await rig.loop.iterate(repositoryID: F.repository.id)
        try await rig.github.removeLabel(
            IssueLabel.blocked,
            from: 1,
            in: F.repository
        )
        await rig.loop.iterate(repositoryID: F.repository.id)
        #expect(await rig.notifications.badge == 0)
        try await rig.github.addLabel(
            IssueLabel.blocked,
            to: 1,
            in: F.repository
        )
        await rig.loop.iterate(repositoryID: F.repository.id)
        let notifies = await rig.notifications.calls.filter {
            $0.hasPrefix("notify")
        }
        #expect(notifies.count == 2)
        #expect(await rig.notifications.badge == 1)
    }

    @Test func placeholderIsResolvedOnIteration() async {
        let placeholder = Repository(
            id: F.repository.id,
            owner: F.repository.owner,
            name: F.repository.name,
            isPrivate: false,
            defaultBranch: "main",
            isPlaceholder: true
        )
        let rig = rig(repository: placeholder)
        await rig.github.setRepositories([F.repository])
        await rig.loop.iterate(repositoryID: placeholder.id)
        #expect(rig.workspace.repositories == [F.repository])
    }

    @Test func failedAccountLoadIsRetriedOnTheNextPass() async {
        let rig = rig()
        await rig.github.setError(.offline)
        await rig.loop.iterate(repositoryID: F.repository.id)
        #expect(rig.workspace.account == nil)
        await rig.github.setError(nil)
        await rig.loop.iterate(repositoryID: F.repository.id)
        #expect(rig.workspace.account == "sam-rivera")
    }

    @Test func loadedAccountIsNotFetchedAgain() async {
        let rig = rig()
        rig.workspace.account = "me"
        await rig.loop.iterate(repositoryID: F.repository.id)
        #expect(await !rig.github.calls.contains("currentUser"))
    }
}
