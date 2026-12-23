import Foundation
import Testing
@testable import ProjectManager

struct DefaultWorktreeServiceTests {
    private let repositoryID = "o/n"

    private struct Fixture {
        let root: URL
        let worktree: URL
        let paths: AppPaths
    }

    private func fixture() throws -> Fixture {
        let root = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        let paths = AppPaths(root: root)
        let worktree = paths.worktree(for: repositoryID, issue: 7)
        try FileManager.default.createDirectory(
            at: worktree,
            withIntermediateDirectories: true
        )
        return Fixture(root: root, worktree: worktree, paths: paths)
    }

    private func output(
        _ stdout: String,
        status: Int32 = 0
    ) -> ProcessOutput {
        ProcessOutput(status: status, stdout: stdout, stderr: "")
    }

    private let commonDirKey =
        "git rev-parse --path-format=absolute --git-common-dir"

    private func commonDir() -> ProcessOutput {
        output("/tmp/some-clone/.git\n")
    }

    @Test func removeRefusesUnpushedWork() async throws {
        let fixture = try fixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let runner = MockProcessRunner(
            outputs: ["git status --porcelain": output(" M a.swift\n")]
        )
        let service = DefaultWorktreeService(
            runner: runner,
            locator: MockExecutableLocator(),
            paths: fixture.paths
        )
        await #expect(throws: WorktreeError.unpushedWork) {
            try await service.remove(
                at: fixture.worktree,
                discardingWork: false
            )
        }
        let calls = await runner.calls
        #expect(!calls.contains { $0.hasPrefix("git worktree remove") })
    }

    @Test func removeRefusesUnpushedCommitsWithoutUpstream() async throws {
        let fixture = try fixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let runner = MockProcessRunner(outputs: [
            "git rev-parse --abbrev-ref @{u}": output("", status: 128),
            "git symbolic-ref --short refs/remotes/origin/HEAD":
                output("origin/main\n"),
            "git log origin/main..HEAD --oneline": output("abc1234 Work\n")
        ])
        let service = DefaultWorktreeService(
            runner: runner,
            locator: MockExecutableLocator(),
            paths: fixture.paths
        )
        #expect(try await service.hasUnpushedWork(at: fixture.worktree))
    }

    @Test func discardingRemovesFromTheClone() async throws {
        let fixture = try fixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let runner = MockProcessRunner(
            outputs: [
                "git status --porcelain": output(" M a.swift\n"),
                commonDirKey: commonDir()
            ]
        )
        let service = DefaultWorktreeService(
            runner: runner,
            locator: MockExecutableLocator(),
            paths: fixture.paths
        )
        try await service.remove(at: fixture.worktree, discardingWork: true)
        let calls = await runner.calls
        let expected = "git worktree remove --force \(fixture.worktree.path)"
        #expect(calls.contains(expected))
    }

    @Test func cleanWorktreeIsRemoved() async throws {
        let fixture = try fixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let runner = MockProcessRunner(outputs: [commonDirKey: commonDir()])
        let service = DefaultWorktreeService(
            runner: runner,
            locator: MockExecutableLocator(),
            paths: fixture.paths
        )
        try await service.remove(at: fixture.worktree, discardingWork: false)
        let calls = await runner.calls
        #expect(calls.contains { $0.hasPrefix("git worktree remove --force") })
    }

    @Test func worktreesListsIssueFolders() async throws {
        let fixture = try fixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let service = DefaultWorktreeService(
            runner: MockProcessRunner(),
            locator: MockExecutableLocator(),
            paths: fixture.paths
        )
        try Data().write(
            to: fixture.worktree.deletingLastPathComponent()
                .appending(path: "7.settings.json")
        )
        let list = try await service.worktrees()
        #expect(list.map(\.lastPathComponent) == ["7"])
    }

    private func repository() -> Repository {
        Repository(
            id: repositoryID,
            owner: "o",
            name: "n",
            isPrivate: false,
            defaultBranch: "main"
        )
    }

    @Test func removeDerivesCloneFromGitCommonDir() async throws {
        let fixture = try fixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let runner = MockProcessRunner(outputs: [commonDirKey: commonDir()])
        let service = DefaultWorktreeService(
            runner: runner,
            locator: MockExecutableLocator(),
            paths: fixture.paths
        )
        try await service.remove(at: fixture.worktree, discardingWork: true)
        let calls = await runner.calls
        #expect(calls.contains(commonDirKey))
        #expect(calls.contains { $0.hasPrefix("git worktree remove") })
    }

    private let probeKey =
        "git rev-parse --verify --quiet refs/remotes/origin/issue/7-x"

    private func temporaryRoot() -> URL {
        FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
    }

    private func prepare(
        root: URL,
        runner: MockProcessRunner,
        base: String = "main"
    ) async throws -> URL {
        let service = DefaultWorktreeService(
            runner: runner,
            locator: MockExecutableLocator(),
            paths: AppPaths(root: root)
        )
        return try await service.prepare(
            repository(),
            clone: URL(filePath: "/tmp/some-clone"),
            issue: 7,
            branch: "issue/7-x",
            base: base
        )
    }

    @Test func prepareFetchesAndAddsWorktreeWithoutCloning() async throws {
        let root = temporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let runner = MockProcessRunner(
            outputs: [probeKey: output("", status: 1)]
        )
        let url = try await prepare(root: root, runner: runner)
        let paths = AppPaths(root: root)
        #expect(url == paths.worktree(for: repositoryID, issue: 7))
        let calls = await runner.calls
        #expect(calls[0] == "git rev-parse --git-dir")
        #expect(calls[1] == "git fetch --prune origin")
        #expect(calls[2] == probeKey)
        #expect(
            calls[3] == "git worktree add --no-track -B issue/7-x "
                + "\(url.path) origin/main"
        )
        #expect(!calls.contains { $0.hasPrefix("git clone") })
    }

    @Test func prepareStartsFromExistingRemoteBranch() async throws {
        let root = temporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let runner = MockProcessRunner()
        let url = try await prepare(root: root, runner: runner)
        let calls = await runner.calls
        let add = "git worktree add -B issue/7-x \(url.path) origin/issue/7-x"
        let index = try #require(calls.firstIndex(of: add))
        #expect(
            calls.dropFirst(index + 1).first
                == "git branch --set-upstream-to=origin/issue/7-x issue/7-x"
        )
        #expect(!calls.contains { $0.hasSuffix("origin/main") })
    }

    @Test func prepareStartsNewBranchFromDefaultBranch() async throws {
        let root = temporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let runner = MockProcessRunner(
            outputs: [probeKey: output("", status: 1)]
        )
        let url = try await prepare(root: root, runner: runner)
        let calls = await runner.calls
        #expect(
            calls.contains(
                "git worktree add --no-track -B issue/7-x "
                    + "\(url.path) origin/main"
            )
        )
        #expect(!calls.contains { $0.contains("--set-upstream-to") })
    }

    @Test func prepareStartsStackedBranchFromParentBranch() async throws {
        let root = temporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let runner = MockProcessRunner(
            outputs: [probeKey: output("", status: 1)]
        )
        let url = try await prepare(
            root: root,
            runner: runner,
            base: "pm/issue-5"
        )
        let calls = await runner.calls
        #expect(
            calls.contains(
                "git worktree add --no-track -B issue/7-x "
                    + "\(url.path) origin/pm/issue-5"
            )
        )
    }

    @Test func prepareThrowsWhenFolderIsNotARepository() async throws {
        let runner = MockProcessRunner(outputs: [
            "git rev-parse --git-dir": output("", status: 128)
        ])
        let service = DefaultWorktreeService(
            runner: runner,
            locator: MockExecutableLocator(),
            paths: AppPaths(root: URL(filePath: "/tmp/pm-nope"))
        )
        let target = repository()
        await #expect(throws: WorktreeError.notARepository) {
            try await service.prepare(
                target,
                clone: URL(filePath: "/tmp/some-clone"),
                issue: 7,
                branch: "b",
                base: "main"
            )
        }
    }
}
