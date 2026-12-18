import Foundation
import Testing
@testable import ProjectManager

struct DefaultWorktreeServiceCleanUpTests {
    private let repository = Repository(
        id: "o/n",
        owner: "o",
        name: "n",
        isPrivate: false,
        defaultBranch: "main"
    )
    private let clone = URL(filePath: "/tmp/some-clone")
    private let branchCheck =
        "git rev-parse --verify --quiet refs/heads/pm/issue-7"

    private struct Fixture {
        let root: URL
        let worktree: URL
        let paths: AppPaths
    }

    private func fixture(hasWorktree: Bool = true) throws -> Fixture {
        let root = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        let paths = AppPaths(root: root)
        let worktree = paths.worktree(for: repository.id, issue: 7)
        try FileManager.default.createDirectory(
            at: worktree,
            withIntermediateDirectories: true
        )
        if hasWorktree {
            try Data().write(to: worktree.appending(path: ".git"))
        }
        return Fixture(root: root, worktree: worktree, paths: paths)
    }

    private func output(
        _ stdout: String,
        status: Int32 = 0
    ) -> ProcessOutput {
        ProcessOutput(status: status, stdout: stdout, stderr: "")
    }

    private func cleanUp(
        _ fixture: Fixture,
        runner: MockProcessRunner,
        branch: String = "pm/issue-7"
    ) async throws {
        let service = DefaultWorktreeService(
            runner: runner,
            locator: MockExecutableLocator(),
            paths: fixture.paths
        )
        try await service.cleanUp(
            repository,
            clone: clone,
            issue: 7,
            branch: branch,
            mergedHead: "abc"
        )
    }

    private func remove(_ url: URL) {
        do {
            try FileManager.default.removeItem(at: url)
        } catch {
            Testing.Issue.record(error)
        }
    }

    @Test func mergedWorktreeAndBranchAreRemovedInOrder() async throws {
        let fixture = try fixture()
        defer { remove(fixture.root) }
        let runner = MockProcessRunner()
        try await cleanUp(fixture, runner: runner)
        let calls = await runner.calls
        let expected = [
            "git worktree remove --force \(fixture.worktree.path)",
            "git worktree prune",
            "git branch -D pm/issue-7",
            "git fetch --prune origin"
        ]
        #expect(calls.filter { expected.contains($0) } == expected)
    }

    @Test(arguments: [
        (
            "git status --porcelain",
            ProcessOutput(status: 0, stdout: " M a.swift\n", stderr: "")
        ),
        (
            "git merge-base --is-ancestor HEAD abc",
            ProcessOutput(status: 1, stdout: "", stderr: "")
        )
    ])
    func unmergedWorkIsKept(
        key: String,
        result: ProcessOutput
    ) async throws {
        let fixture = try fixture()
        defer { remove(fixture.root) }
        let runner = MockProcessRunner(outputs: [key: result])
        await #expect(throws: WorktreeError.unpushedWork) {
            try await cleanUp(fixture, runner: runner)
        }
        let calls = await runner.calls
        #expect(!calls.contains { $0.hasPrefix("git worktree remove") })
        #expect(!calls.contains { $0.hasPrefix("git branch -D") })
    }

    @Test func branchBeyondTheMergedHeadIsKept() async throws {
        let fixture = try fixture(hasWorktree: false)
        defer { remove(fixture.root) }
        let ancestor =
            "git merge-base --is-ancestor refs/heads/pm/issue-7 abc"
        let runner = MockProcessRunner(
            outputs: [ancestor: output("", status: 1)]
        )
        try await cleanUp(fixture, runner: runner)
        let calls = await runner.calls
        #expect(calls.contains(branchCheck))
        #expect(!calls.contains { $0.hasPrefix("git branch -D") })
        #expect(!calls.contains { $0.hasPrefix("git worktree remove") })
        #expect(calls.contains("git fetch --prune origin"))
    }

    @Test func otherBranchesAreNeverDeleted() async throws {
        let fixture = try fixture(hasWorktree: false)
        defer { remove(fixture.root) }
        let runner = MockProcessRunner()
        try await cleanUp(fixture, runner: runner, branch: "feature/x")
        let calls = await runner.calls
        #expect(!calls.contains { $0.hasPrefix("git branch -D") })
    }

    @Test func missingMergedCommitIsFetched() async throws {
        let fixture = try fixture(hasWorktree: false)
        defer { remove(fixture.root) }
        let runner = MockProcessRunner(outputs: [
            "git cat-file -e abc^{commit}": output("", status: 128)
        ])
        try await cleanUp(fixture, runner: runner)
        #expect(await runner.calls.contains("git fetch origin abc"))
    }

    @Test func settingsFileIsDeleted() async throws {
        let fixture = try fixture()
        defer { remove(fixture.root) }
        let file = fixture.paths.settingsFile(forWorktree: fixture.worktree)
        try Data().write(to: file)
        try await cleanUp(fixture, runner: MockProcessRunner())
        #expect(!FileManager.default.fileExists(atPath: file.path))
    }

    private func derivedData(
        _ name: String,
        workspacePath: String,
        in fixture: Fixture
    ) throws -> URL {
        let folder = fixture.paths.derivedData
            .appending(path: name, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(
            at: folder,
            withIntermediateDirectories: true
        )
        let data = try PropertyListSerialization.data(
            fromPropertyList: ["WorkspacePath": workspacePath],
            format: .xml,
            options: 0
        )
        try data.write(to: folder.appending(path: "info.plist"))
        return folder
    }

    @Test func onlyTheWorktreesDerivedDataIsDeleted() async throws {
        let fixture = try fixture()
        defer { remove(fixture.root) }
        let own = try derivedData(
            "App-own",
            workspacePath: fixture.worktree.path + "/App.xcodeproj",
            in: fixture
        )
        // Issue 70 shares the path prefix of issue 7.
        let sibling = try derivedData(
            "App-sibling",
            workspacePath: fixture.worktree.path + "0/App.xcodeproj",
            in: fixture
        )
        try await cleanUp(fixture, runner: MockProcessRunner())
        #expect(!FileManager.default.fileExists(atPath: own.path))
        #expect(FileManager.default.fileExists(atPath: sibling.path))
    }
}
