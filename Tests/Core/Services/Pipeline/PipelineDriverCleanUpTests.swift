import Foundation
import Testing
@testable import ProjectManager

@MainActor
struct PipelineDriverCleanUpTests {
    private typealias F = PipelineFixtures

    private struct Rig {
        let driver: PipelineDriver
        let workspace: Workspace
        let runner: MockAgentRunner
        let worktrees: MockWorktreeService
    }

    private let call = "cleanUp o/r#1 pm/issue-1 sha1 \(F.localPath)"

    private func rig(
        issues: [ProjectManager.Issue] = [],
        engine: any PipelineEngine = DefaultPipelineEngine()
    ) -> Rig {
        let workspace = Workspace(
            repositories: [F.repository],
            issues: [F.repository.id: issues],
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
            engine: engine
        )
        return Rig(
            driver: driver,
            workspace: workspace,
            runner: runner,
            worktrees: worktrees
        )
    }

    @Test func mergedPullRequestIsCleanedUpOnce() async {
        let rig = rig()
        await rig.driver.tick(F.repository)
        await rig.driver.tick(F.repository)
        #expect(await rig.worktrees.calls == [call])
    }

    @Test(arguments: [WorktreeError.unpushedWork, .notFound])
    func keptWorkIsNotAskedAgain(error: WorktreeError) async {
        let rig = rig()
        await rig.worktrees.setError(error)
        await rig.driver.tick(F.repository)
        await rig.driver.tick(F.repository)
        #expect(await rig.worktrees.calls == [call])
    }

    @Test func gitFailureIsRetried() async {
        let rig = rig()
        await rig.worktrees.setError(.gitFailed("locked"))
        await rig.driver.tick(F.repository)
        await rig.worktrees.setError(nil)
        await rig.driver.tick(F.repository)
        await rig.driver.tick(F.repository)
        #expect(await rig.worktrees.calls == [call, call])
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
        #expect(await rig.worktrees.calls == [call])
        #expect(await rig.runner.calls.isEmpty)
        #expect(rig.workspace.runs.isEmpty)
    }
}
