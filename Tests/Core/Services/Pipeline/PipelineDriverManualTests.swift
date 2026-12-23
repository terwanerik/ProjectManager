import Foundation
import Testing
@testable import ProjectManager

@MainActor
struct PipelineDriverManualTests {
    private typealias F = PipelineFixtures

    private struct Rig {
        let driver: PipelineDriver
        let workspace: Workspace
    }

    private func rig(
        status: IssueStatus = .backlog,
        runs: [AgentRun] = []
    ) -> Rig {
        let id = F.repository.id
        let issues = [F.issue(1, status: status)]
        let workspace = Workspace(
            repositories: [F.repository],
            issues: [id: issues],
            runs: runs,
            settings: AppSettings(repositories: F.settingsWithFolder([])),
            syncedRepositories: [id]
        )
        let root = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        let now = F.now
        let driver = PipelineDriver(
            workspace: workspace,
            github: MockGitHubService(
                issues: [id: issues],
                collaborators: [id: ["me"]]
            ),
            runner: MockAgentRunner(),
            worktrees: MockWorktreeService(),
            runStore: MockRunStore(),
            paths: AppPaths(root: root),
            writeSettings: { $0.appending(path: "settings.json") },
            engine: MockPipelineEngine(),
            now: { now }
        )
        return Rig(driver: driver, workspace: workspace)
    }

    private func request(_ role: AgentRole) -> ManualStart {
        ManualStart(
            repositoryID: F.repository.id,
            issueNumber: 1,
            role: role
        )
    }

    @Test func manualTriageStartsATriageRun() async {
        let rig = rig()
        rig.workspace.manualStarts = [request(.triage)]
        await rig.driver.tick(F.repository)
        await rig.driver.waitForRuns()
        #expect(rig.workspace.runs.map(\.role) == [.triage])
        #expect(rig.workspace.manualStarts.isEmpty)
    }

    @Test func manualCodeIgnoresTheAttemptLimitAndSetsInProgress() async {
        let failed = (0..<3).map { F.run(.code, .failed, age: Double($0 + 10)) }
        let rig = rig(status: .todo, runs: failed)
        rig.workspace.manualStarts = [request(.code)]
        await rig.driver.tick(F.repository)
        await rig.driver.waitForRuns()
        #expect(rig.workspace.runs.count == 4)
        #expect(rig.workspace.issues[F.repository.id]?[0].status == .inProgress)
        #expect(rig.workspace.comments[F.repository.id] == nil)
    }

    @Test func manualStartWaitsWhileAnotherRunIsActive() async {
        let rig = rig(runs: [F.run(.code, .running, issue: 2)])
        rig.workspace.manualStarts = [request(.triage)]
        await rig.driver.tick(F.repository)
        await rig.driver.waitForRuns()
        #expect(rig.workspace.runs.count == 1)
        #expect(rig.workspace.manualStarts == [request(.triage)])
    }
}
