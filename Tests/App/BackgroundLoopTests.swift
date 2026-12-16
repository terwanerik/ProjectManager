import Foundation
import Testing
@testable import ProjectManager

@MainActor
struct BackgroundLoopTests {
    private typealias F = PipelineFixtures

    private struct Rig {
        let loop: BackgroundLoop
        let workspace: Workspace
        let actions: MockActionsService
        let runner: MockRunnerService
        let notifications: MockNotificationService
    }

    private let question = Question(
        id: 3,
        repositoryID: F.repository.id,
        issueNumber: 1,
        role: .code,
        prompt: "Approve?",
        options: [],
        kind: .approval(prNumber: 3, sha: "abc")
    )

    private func rig(
        isPaused: Bool = false,
        repository: Repository = F.repository
    ) -> Rig {
        let workspace = Workspace(
            repositories: [repository],
            isPaused: isPaused,
            syncedRepositories: [repository.id]
        )
        workspace.settings.repositories = F.settingsWithFolder([])
        let github = MockGitHubService(
            collaborators: [F.repository.id: ["me"]]
        )
        let actions = MockActionsService()
        let runner = MockRunnerService(
            states: [F.repository.id: .idle]
        )
        let notifications = MockNotificationService()
        let driver = PipelineDriver(
            workspace: workspace,
            github: github,
            actions: actions,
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
            engine: MockPipelineEngine(actions: [.askUser(question)])
        )
        let loop = BackgroundLoop(
            workspace: workspace,
            sync: GitHubSync(workspace: workspace, github: github),
            actions: actions,
            runner: runner,
            driver: driver,
            notifications: notifications
        )
        return Rig(
            loop: loop,
            workspace: workspace,
            actions: actions,
            runner: runner,
            notifications: notifications
        )
    }

    @Test func iterationSyncsActionsRunnerThenTicksAndNotifies() async {
        let rig = rig()
        await rig.loop.iterate(repositoryID: F.repository.id)
        #expect(
            await rig.actions.calls
                == ["runs \(F.repository.id)", "workflows \(F.repository.id)"]
        )
        #expect(await rig.runner.calls == ["state \(F.repository.id)"])
        #expect(rig.workspace.runnerStates[F.repository.id] == .idle)
        #expect(rig.workspace.questions == [question])
        #expect(
            await rig.notifications.calls
                == ["notify \(F.repository.id)#3", "setBadge 1"]
        )
    }

    @Test func pausedSkipsTheTick() async {
        let rig = rig(isPaused: true)
        await rig.loop.iterate(repositoryID: F.repository.id)
        #expect(rig.workspace.questions.isEmpty)
        #expect(await rig.actions.calls.count == 2)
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
        #expect(rig.workspace.questions.isEmpty)
        #expect(await rig.actions.calls.count == 2)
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
        #expect(rig.workspace.questions.isEmpty)
    }

    @Test func aQuestionNotifiesOnce() async {
        let rig = rig()
        await rig.loop.iterate(repositoryID: F.repository.id)
        await rig.loop.iterate(repositoryID: F.repository.id)
        let notifies = await rig.notifications.calls.filter {
            $0.hasPrefix("notify")
        }
        #expect(notifies.count == 1)
        #expect(await rig.notifications.badge == 1)
    }

    @Test func actionsFailureDoesNotStopTheIteration() async {
        let rig = rig()
        await rig.actions.setError(.notSignedIn)
        await rig.loop.iterate(repositoryID: F.repository.id)
        #expect(rig.workspace.runnerStates[F.repository.id] == .idle)
        #expect(await rig.notifications.badge == 1)
    }
}
