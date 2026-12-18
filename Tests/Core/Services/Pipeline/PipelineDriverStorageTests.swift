import Foundation
import Testing
@testable import ProjectManager

@MainActor
struct PipelineDriverStorageTests {
    private typealias F = PipelineFixtures

    private struct Rig {
        let driver: PipelineDriver
        let workspace: Workspace
        let runStore: MockRunStore
        let root: URL
    }

    private func rig(
        engine: any PipelineEngine = MockPipelineEngine(),
        comments: [Int: [ProjectManager.Comment]] = [:]
    ) throws -> Rig {
        let id = F.repository.id
        let workspace = Workspace(
            repositories: [F.repository],
            issues: [id: [F.issue(1, status: .inProgress)]],
            comments: [id: comments],
            settings: AppSettings(repositories: F.settingsWithFolder([])),
            syncedRepositories: [id]
        )
        let runStore = MockRunStore()
        let root = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(
            at: root,
            withIntermediateDirectories: true
        )
        let now = F.now
        let driver = PipelineDriver(
            workspace: workspace,
            github: MockGitHubService(
                issues: [id: workspace.issues[id] ?? []],
                collaborators: [id: ["me"]]
            ),
            runner: MockAgentRunner(),
            worktrees: MockWorktreeService(),
            runStore: runStore,
            paths: AppPaths(root: root),
            writeSettings: { $0.appending(path: "settings.json") },
            engine: engine,
            now: { now }
        )
        return Rig(
            driver: driver,
            workspace: workspace,
            runStore: runStore,
            root: root
        )
    }

    private func saveCount(_ rig: Rig) async -> Int {
        await rig.runStore.calls.filter { $0.hasPrefix("save") }.count
    }

    @Test func unreadableRunsWithBackupWarnsAndKeepsSaving() async throws {
        let rig = try rig()
        await rig.runStore.setError(.unreadable(backup: "x"))
        await rig.driver.resumeInterrupted()
        #expect(rig.workspace.storageWarning?.contains("x") == true)
        await rig.runStore.setError(nil)
        await rig.runStore.setRuns([F.run(.code, .running)])
        await rig.driver.resumeInterrupted()
        await rig.driver.waitForRuns()
        #expect(await saveCount(rig) > 0)
    }

    @Test func unreadableRunsThatCannotMoveAreNeverOverwritten() async throws {
        let rig = try rig(
            engine: MockPipelineEngine(
                actions: [
                    .startAgent(
                        .code,
                        issue: 1,
                        task: .code(brief: nil, commentID: nil)
                    )
                ]
            )
        )
        await rig.runStore.setError(.unreadable(backup: nil))
        await rig.driver.resumeInterrupted()
        #expect(rig.workspace.storageWarning != nil)
        await rig.runStore.setError(nil)
        await rig.driver.tick(F.repository)
        await rig.driver.waitForRuns()
        // The run started, but nothing was written.
        #expect(!rig.workspace.runs.isEmpty)
        #expect(await saveCount(rig) == 0)
    }

    @Test func unreadableProcessedFileSeedsAndWarns() async throws {
        let rig = try rig(comments: [1: [F.comment(10)]])
        let file = rig.root.appending(path: "processed.json")
        try Data("nope".utf8).write(to: file)
        await rig.driver.tick(F.repository)
        #expect(rig.workspace.storageWarning != nil)
        let backups = try FileManager.default.contentsOfDirectory(
            atPath: rig.root.path
        ).filter { $0.hasPrefix("processed.unreadable-") }
        #expect(backups.count == 1)
        let load = await ProcessedCommentStore(url: file).load()
        guard case .loaded(let stored) = load else {
            Testing.Issue.record("Expected a new file, got \(load)")
            return
        }
        #expect(stored.comments == [10])
    }

    @Test func unmovableProcessedFileStopsTheTick() async throws {
        let rig = try rig(
            engine: MockPipelineEngine(
                actions: [
                    .startAgent(
                        .code,
                        issue: 1,
                        task: .code(brief: nil, commentID: nil)
                    )
                ]
            )
        )
        let file = rig.root.appending(path: "processed.json")
        try Data("nope".utf8).write(to: file)
        try FileManager.default.setAttributes(
            [.posixPermissions: 0o555],
            ofItemAtPath: rig.root.path
        )
        defer {
            do {
                try FileManager.default.setAttributes(
                    [.posixPermissions: 0o755],
                    ofItemAtPath: rig.root.path
                )
                try FileManager.default.removeItem(at: rig.root)
            } catch {
                Testing.Issue.record(error)
            }
        }
        await rig.driver.tick(F.repository)
        #expect(rig.workspace.storageWarning != nil)
        #expect(rig.workspace.runs.isEmpty)
        #expect(
            try String(contentsOf: file, encoding: .utf8) == "nope"
        )
    }
}
