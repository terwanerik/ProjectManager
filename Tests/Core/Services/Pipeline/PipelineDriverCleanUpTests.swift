import Foundation
import Synchronization
import Testing
@testable import ProjectManager

nonisolated private final class TestClock: Sendable {
    private let date: Mutex<Date>

    public init(_ date: Date) {
        self.date = Mutex(date)
    }

    public var now: Date { date.withLock { $0 } }

    public func advance(by seconds: TimeInterval) {
        date.withLock { $0 = $0.addingTimeInterval(seconds) }
    }
}

@MainActor
struct PipelineDriverCleanUpTests {
    private typealias F = PipelineFixtures

    private struct Rig {
        let driver: PipelineDriver
        let workspace: Workspace
        let runner: MockAgentRunner
        let worktrees: MockWorktreeService
        let clock: TestClock
    }

    /// The calls other than the periodic sweep.
    private func cleanCalls(_ rig: Rig) async -> [String] {
        await rig.worktrees.calls.filter { !$0.hasPrefix("sweep") }
    }

    private func sweepCalls(_ rig: Rig) async -> [String] {
        await rig.worktrees.calls.filter { $0.hasPrefix("sweep") }
    }

    private let call = "cleanUp o/r#1 pm/issue-1 sha1 \(F.localPath)"

    private func rig(
        issues: [ProjectManager.Issue] = [],
        runs: [AgentRun] = [],
        engine: any PipelineEngine = DefaultPipelineEngine()
    ) -> Rig {
        let workspace = Workspace(
            repositories: [F.repository],
            issues: [F.repository.id: issues],
            runs: runs,
            settings: AppSettings(
                repositories: F.settingsWithFolder([])
            ),
            syncedRepositories: [F.repository.id]
        )
        workspace.pullRequests[F.repository.id] = [
            F.pullRequest(5, state: .merged)
        ]
        let runner = MockAgentRunner()
        let worktrees = MockWorktreeService()
        let root = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        let clock = TestClock(F.now)
        let driver = PipelineDriver(
            workspace: workspace,
            github: MockGitHubService(
                issues: [F.repository.id: issues],
                collaborators: [F.repository.id: ["me"]]
            ),
            runner: runner,
            worktrees: worktrees,
            runStore: MockRunStore(),
            paths: AppPaths(root: root),
            writeSettings: { $0.appending(path: "settings.json") },
            engine: engine,
            now: { clock.now }
        )
        return Rig(
            driver: driver,
            workspace: workspace,
            runner: runner,
            worktrees: worktrees,
            clock: clock
        )
    }

    @Test func mergedPullRequestIsCleanedUpOnce() async {
        let rig = rig()
        await rig.driver.tick(F.repository)
        await rig.driver.tick(F.repository)
        #expect(await cleanCalls(rig) == [call])
    }

    @Test(arguments: [WorktreeError.unpushedWork, .notFound])
    func keptWorkIsNotAskedAgain(error: WorktreeError) async {
        let rig = rig()
        await rig.worktrees.setError(error)
        await rig.driver.tick(F.repository)
        await rig.driver.tick(F.repository)
        #expect(await cleanCalls(rig) == [call])
    }

    @Test func gitFailureIsRetried() async {
        let rig = rig()
        await rig.worktrees.setError(.gitFailed("locked"))
        await rig.driver.tick(F.repository)
        await rig.worktrees.setError(nil)
        await rig.driver.tick(F.repository)
        await rig.driver.tick(F.repository)
        #expect(await cleanCalls(rig) == [call, call])
    }

    @Test func cleanUpOnlyTickStartsNoAgent() async {
        let start = PipelineAction.startAgent(
            .triage,
            issue: 2,
            task: .triageNew
        )
        let cleanUp = PipelineAction.cleanUp(
            issue: 1,
            pullRequest: 5,
            branch: "pm/issue-1",
            mergedHead: "sha1"
        )
        let rig = rig(
            issues: [F.issue(2)],
            engine: MockPipelineEngine(actions: [start, cleanUp])
        )
        await rig.driver.tick(F.repository, cleanUpOnly: true)
        await rig.driver.waitForRuns()
        #expect(await cleanCalls(rig) == [call])
        #expect(await rig.runner.calls.isEmpty)
        #expect(rig.workspace.runs.isEmpty)
    }

    private func sweepCall(keeping: [Int]) -> String {
        "sweep \(F.repository.id) \(F.localPath) keeping \(keeping)"
    }

    @Test func sweepRunsOnceWithinTheInterval() async {
        let rig = rig(
            issues: [F.issue(1, status: .done), F.issue(2)],
            engine: MockPipelineEngine(actions: [])
        )
        await rig.driver.tick(F.repository)
        await rig.driver.tick(F.repository)
        #expect(await sweepCalls(rig) == [sweepCall(keeping: [2])])
    }

    @Test func sweepRunsAgainAfterTheInterval() async {
        let rig = rig(engine: MockPipelineEngine(actions: []))
        await rig.driver.tick(F.repository)
        rig.clock.advance(by: 601)
        await rig.driver.tick(F.repository)
        #expect(await sweepCalls(rig).count == 2)
    }

    @Test func sweepKeepsIssuesWithActiveRuns() async {
        let rig = rig(
            issues: [F.issue(1, status: .done)],
            runs: [F.run(.code, .running, issue: 1)],
            engine: MockPipelineEngine(actions: [])
        )
        await rig.driver.tick(F.repository)
        #expect(await sweepCalls(rig) == [sweepCall(keeping: [1])])
    }

    @Test func sweepRunsWhilePaused() async {
        let rig = rig(engine: MockPipelineEngine(actions: []))
        await rig.driver.tick(F.repository, cleanUpOnly: true)
        #expect(await sweepCalls(rig).count == 1)
    }
}
