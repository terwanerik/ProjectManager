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

    private let privateRepository = Repository(
        id: "o/p",
        owner: "o",
        name: "p",
        isPrivate: true,
        defaultBranch: "main"
    )

    private final class Clock {
        var date = Date(timeIntervalSince1970: 1_000_000)
    }

    @MainActor
    private final class WorkspaceBox {
        var workspace: Workspace?
        var removed = false

        func remove() {
            removed = true
            workspace?.repositories = []
        }
    }

    /// Holds `GatedRunner.ensureRunning` until the test releases it.
    private actor Gate {
        private(set) var entered = false
        private(set) var released = false
        private var continuation: CheckedContinuation<Void, Never>?

        func wait() async {
            entered = true
            guard !released else { return }
            await withCheckedContinuation { continuation = $0 }
        }

        func release() {
            released = true
            continuation?.resume()
            continuation = nil
        }
    }

    private struct GatedRunner: RunnerService {
        let gate: Gate

        func state(for repository: Repository) async -> RunnerState {
            await gate.released ? .idle : .offline
        }
        func install(for repository: Repository) async throws(RunnerError) {}
        func start(for repository: Repository) async throws(RunnerError) {}
        func ensureRunning(
            for repository: Repository
        ) async throws(RunnerError) {
            await gate.wait()
        }
        func stop(for repository: Repository) async {}
        func restart(for repository: Repository) async throws(RunnerError) {}
    }

    /// Removes its repository while the loop waits for `ensureRunning`.
    private struct RemovingRunner: RunnerService {
        let box: WorkspaceBox

        func state(for repository: Repository) async -> RunnerState {
            await box.removed ? .idle : .offline
        }
        func install(for repository: Repository) async throws(RunnerError) {}
        func start(for repository: Repository) async throws(RunnerError) {}
        func ensureRunning(
            for repository: Repository
        ) async throws(RunnerError) {
            await box.remove()
        }
        func stop(for repository: Repository) async {}
        func restart(for repository: Repository) async throws(RunnerError) {}
    }

    private func rig(
        isPaused: Bool = false,
        repository: Repository = F.repository,
        runnerEnabled: Bool = true,
        runnerState: RunnerState = .idle,
        clock: Clock = Clock(),
        loopRunner: (any RunnerService)? = nil
    ) -> Rig {
        let workspace = Workspace(
            repositories: [repository],
            isPaused: isPaused,
            syncedRepositories: [repository.id]
        )
        workspace.settings.repositories = F.settingsWithFolder(
            [
                RepositorySettings(
                    repositoryID: repository.id,
                    runnerEnabled: runnerEnabled
                )
            ],
            for: [repository.id]
        )
        let github = MockGitHubService(
            collaborators: [F.repository.id: ["me"]]
        )
        let actions = MockActionsService()
        let runner = MockRunnerService(
            states: [repository.id: runnerState]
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
            runner: loopRunner ?? runner,
            driver: driver,
            notifications: notifications,
            now: { clock.date }
        )
        return Rig(
            loop: loop,
            workspace: workspace,
            github: github,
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

    /// One iteration, then the runner start it began.
    private func settle(_ rig: Rig, _ id: String) async {
        await rig.loop.iterate(repositoryID: id)
        await rig.loop.runnerTask(for: id)?.value
    }

    private func ensureCalls(_ rig: Rig) async -> Int {
        await rig.runner.calls.filter { $0.hasPrefix("ensureRunning") }.count
    }

    @Test func enabledPrivateRepositoryEnsuresTheRunner() async {
        let rig = rig(repository: privateRepository, runnerState: .offline)
        await settle(rig, privateRepository.id)
        #expect(await ensureCalls(rig) == 1)
        #expect(rig.workspace.runnerStates[privateRepository.id] == .idle)
    }

    @Test func publicRepositoryNeverEnsuresTheRunner() async {
        let rig = rig()
        await settle(rig, F.repository.id)
        #expect(await ensureCalls(rig) == 0)
    }

    @Test func failureWaitsAMinuteThenRetriesWithDoubling() async {
        let clock = Clock()
        let rig = rig(
            repository: privateRepository,
            runnerState: .notInstalled,
            clock: clock
        )
        await rig.runner.setError(.registrationFailed("x"))
        let id = privateRepository.id

        await settle(rig, id)
        #expect(await ensureCalls(rig) == 1)
        #expect(
            rig.workspace.runnerStates[id] == .failed(
                message: RunnerError.registrationFailed("x")
                    .localizedDescription
            )
        )

        clock.date.addTimeInterval(59)
        await settle(rig, id)
        #expect(await ensureCalls(rig) == 1)

        clock.date.addTimeInterval(2)
        await settle(rig, id)
        #expect(await ensureCalls(rig) == 2)

        clock.date.addTimeInterval(119)
        await settle(rig, id)
        #expect(await ensureCalls(rig) == 2)
        clock.date.addTimeInterval(2)
        await settle(rig, id)
        #expect(await ensureCalls(rig) == 3)
    }

    @Test func successResetsTheBackoff() async {
        let clock = Clock()
        let rig = rig(
            repository: privateRepository,
            runnerState: .offline,
            clock: clock
        )
        await rig.runner.setError(.registrationFailed("x"))
        await settle(rig, privateRepository.id)
        await rig.runner.setError(nil)
        clock.date.addTimeInterval(61)
        await settle(rig, privateRepository.id)
        await settle(rig, privateRepository.id)
        #expect(await ensureCalls(rig) == 3)
    }

    @Test func disabledRunningRunnerIsStopped() async {
        let rig = rig(
            repository: privateRepository,
            runnerEnabled: false,
            runnerState: .idle
        )
        await settle(rig, privateRepository.id)
        #expect(await ensureCalls(rig) == 0)
        #expect(
            await rig.runner.calls.contains("stop \(privateRepository.id)")
        )
        #expect(rig.workspace.runnerStates[privateRepository.id] == .offline)
    }

    @Test func removedRepositoryGetsNoWorkspaceWrites() async {
        let box = WorkspaceBox()
        let id = privateRepository.id
        let rig = rig(
            repository: privateRepository,
            loopRunner: RemovingRunner(box: box)
        )
        box.workspace = rig.workspace
        await settle(rig, id)
        // The iteration wrote `.offline`; the start task, which removed the
        // repository, must not have overwritten it with `.idle`.
        #expect(rig.workspace.runnerStates[id] == .offline)
    }

    @Test func iterationDoesNotWaitForTheRunnerStart() async {
        let gate = Gate()
        let id = privateRepository.id
        let rig = rig(
            repository: privateRepository,
            loopRunner: GatedRunner(gate: gate)
        )
        // Would never return if `iterate` awaited the held `ensureRunning`.
        await rig.loop.iterate(repositoryID: id)
        let task = rig.loop.runnerTask(for: id)
        #expect(task != nil)
        for _ in 0..<1000 where !(await gate.entered) {
            await Task.yield()
        }
        #expect(await gate.entered)
        #expect(rig.loop.runnerTask(for: id) != nil)

        await gate.release()
        await task?.value
        #expect(rig.workspace.runnerStates[id] == .idle)
        #expect(rig.loop.runnerTask(for: id) == nil)
    }

    private var privatePlaceholder: Repository {
        Repository(
            id: privateRepository.id,
            owner: privateRepository.owner,
            name: privateRepository.name,
            isPrivate: false,
            defaultBranch: "main",
            isPlaceholder: true
        )
    }

    @Test func runnerIsEnsuredBeforeTheSync() async {
        let rig = rig(repository: privateRepository, runnerState: .offline)
        let gate = Gate()
        await rig.github.setIssuesGate { await gate.wait() }
        let id = privateRepository.id
        let iteration = Task { await rig.loop.iterate(repositoryID: id) }
        for _ in 0..<1000 where !(await gate.entered) {
            await Task.yield()
        }
        #expect(await gate.entered)
        await rig.loop.runnerTask(for: id)?.value
        #expect(await ensureCalls(rig) == 1)

        await gate.release()
        await iteration.value
    }

    @Test func placeholderIsResolvedThenItsRunnerEnsured() async {
        let rig = rig(
            repository: privatePlaceholder,
            runnerState: .offline
        )
        await rig.github.setRepositories([privateRepository])
        await settle(rig, privateRepository.id)
        #expect(rig.workspace.repositories == [privateRepository])
        #expect(await ensureCalls(rig) == 1)
    }

    @Test func unresolvedPlaceholderSkipsTheRunner() async {
        let rig = rig(
            repository: privatePlaceholder,
            runnerState: .offline
        )
        await settle(rig, privateRepository.id)
        #expect(rig.workspace.repositories == [privatePlaceholder])
        #expect(await ensureCalls(rig) == 0)
    }
}
