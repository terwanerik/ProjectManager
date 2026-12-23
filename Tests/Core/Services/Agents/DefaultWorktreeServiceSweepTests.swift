import Foundation
import Testing
@testable import ProjectManager

/// Real git: the checks are about trees, which a mock cannot tell.
struct DefaultWorktreeServiceSweepTests {
    private let repository = Repository(
        id: "o/n",
        owner: "o",
        name: "n",
        isPrivate: false,
        defaultBranch: "main"
    )

    private struct Fixture {
        let root: URL
        let clone: URL
        let paths: AppPaths
        let service: DefaultWorktreeService
    }

    /// No user config: signing or a missing identity would fail commits.
    private static let environment = [
        "GIT_CONFIG_GLOBAL": "/dev/null",
        "GIT_CONFIG_NOSYSTEM": "1",
        "GIT_AUTHOR_NAME": "Test",
        "GIT_AUTHOR_EMAIL": "test@example.com",
        "GIT_COMMITTER_NAME": "Test",
        "GIT_COMMITTER_EMAIL": "test@example.com"
    ]

    @discardableResult
    private func git(
        _ arguments: [String],
        in directory: URL,
        expecting status: Int32? = 0
    ) async throws -> ProcessOutput {
        let executable = URL(filePath: "/usr/bin/git")
        let output = try await DefaultProcessRunner().run(
            executable,
            arguments: arguments,
            directory: directory,
            environment: Self.environment,
            stdin: nil
        )
        if let status {
            #expect(
                output.status == status,
                "git \(arguments): \(output.stderr)"
            )
        }
        return output
    }

    private func write(_ name: String, _ text: String, in url: URL) throws {
        try text.write(
            to: url.appending(path: name),
            atomically: true,
            encoding: .utf8
        )
    }

    /// Commits `name` with `text` on a new branch off main.
    private func commit(
        _ name: String,
        _ text: String,
        branch: String,
        in clone: URL
    ) async throws {
        try await git(["checkout", "-b", branch, "main"], in: clone)
        try write(name, text, in: clone)
        try await git(["add", "."], in: clone)
        try await git(["commit", "-m", "add \(name)"], in: clone)
        try await git(["checkout", "main"], in: clone)
    }

    private func fixture() async throws -> Fixture {
        let root = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        let origin = root.appending(path: "origin.git")
        let clone = root.appending(path: "clone")
        try FileManager.default.createDirectory(
            at: origin,
            withIntermediateDirectories: true
        )
        try await git(["init", "--bare", "-b", "main"], in: origin)
        try await git(["init", "-b", "main", clone.path], in: root)
        try await git(["remote", "add", "origin", origin.path], in: clone)
        try await git(["config", "user.name", "T"], in: clone)
        try await git(["config", "user.email", "t@example.com"], in: clone)
        try write("base.txt", "base", in: clone)
        try await git(["add", "."], in: clone)
        try await git(["commit", "-m", "base"], in: clone)
        try await git(["push", "-u", "origin", "main"], in: clone)
        try await git(["remote", "set-head", "origin", "main"], in: clone)
        let paths = AppPaths(root: root.appending(path: "app"))
        return Fixture(
            root: root,
            clone: clone,
            paths: paths,
            service: DefaultWorktreeService(
                runner: DefaultProcessRunner(),
                locator: MockExecutableLocator(),
                paths: paths
            )
        )
    }

    /// `pm/issue-7` adds a.txt; main gets the same change as a new commit.
    private func rebased(_ fixture: Fixture) async throws {
        try await commit(
            "a.txt",
            "x",
            branch: "pm/issue-7",
            in: fixture.clone
        )
        try await git(["cherry-pick", "pm/issue-7"], in: fixture.clone)
        try await git(["push", "origin", "main"], in: fixture.clone)
    }

    private func branchExists(_ fixture: Fixture) async throws -> Bool {
        let result = try await git(
            ["rev-parse", "--verify", "--quiet", "refs/heads/pm/issue-7"],
            in: fixture.clone,
            expecting: nil
        )
        return result.status == 0
    }

    private func sweep(
        _ fixture: Fixture,
        keeping: Set<Int> = []
    ) async throws -> WorktreeSweep {
        try await fixture.service.sweep(
            repository,
            clone: fixture.clone,
            keeping: keeping
        )
    }

    private func addWorktree(_ fixture: Fixture) async throws -> URL {
        let worktree = fixture.paths.worktree(for: repository.id, issue: 7)
        try FileManager.default.createDirectory(
            at: worktree.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try await git(
            [
                "worktree", "add", worktree.path, "-b", "pm/issue-7",
                "origin/main"
            ],
            in: fixture.clone
        )
        return worktree
    }

    @Test func rebasedBranchIsRemoved() async throws {
        let fixture = try await fixture()
        try await rebased(fixture)
        let result = try await sweep(fixture)
        #expect(result.removed == [7])
        #expect(try await !branchExists(fixture))
    }

    @Test func workThatLandedElsewhereIsRemoved() async throws {
        let fixture = try await fixture()
        try await commit("a.txt", "x", branch: "pm/issue-7", in: fixture.clone)
        try await commit("a.txt", "x", branch: "other", in: fixture.clone)
        try await git(["checkout", "other"], in: fixture.clone)
        try write("b.txt", "y", in: fixture.clone)
        try await git(["add", "."], in: fixture.clone)
        try await git(["commit", "-m", "b"], in: fixture.clone)
        try await git(["checkout", "main"], in: fixture.clone)
        try await git(
            ["merge", "--no-ff", "other", "-m", "m"],
            in: fixture.clone
        )
        try await git(["push", "origin", "main"], in: fixture.clone)
        let result = try await sweep(fixture)
        #expect(result.removed == [7])
        #expect(try await !branchExists(fixture))
    }

    @Test func unmergedWorkIsKept() async throws {
        let fixture = try await fixture()
        try await commit("a.txt", "x", branch: "pm/issue-7", in: fixture.clone)
        let result = try await sweep(fixture)
        #expect(result.kept == [7])
        #expect(result.removed.isEmpty)
        #expect(try await branchExists(fixture))
    }

    @Test func keptIssuesAreUntouched() async throws {
        let fixture = try await fixture()
        try await rebased(fixture)
        let result = try await sweep(fixture, keeping: [7])
        #expect(result == WorktreeSweep())
        #expect(try await branchExists(fixture))
    }

    @Test func dirtyWorktreeIsKept() async throws {
        let fixture = try await fixture()
        let worktree = try await addWorktree(fixture)
        try write("dirty.txt", "x", in: worktree)
        let result = try await sweep(fixture)
        #expect(result.kept == [7])
        #expect(FileManager.default.fileExists(atPath: worktree.path))
    }

    @Test func cleanWorktreeAndSettingsFileAreRemoved() async throws {
        let fixture = try await fixture()
        let worktree = try await addWorktree(fixture)
        let settings = fixture.paths.settingsFile(forWorktree: worktree)
        try Data().write(to: settings)
        let result = try await sweep(fixture)
        #expect(result.removed == [7])
        #expect(!FileManager.default.fileExists(atPath: worktree.path))
        #expect(!FileManager.default.fileExists(atPath: settings.path))
        #expect(try await !branchExists(fixture))
    }

    @Test func unknownBaseRemovesNothing() async throws {
        let fixture = try await fixture()
        try await rebased(fixture)
        // Unreachable origin: else the sweep's fetch restores origin/HEAD.
        try await git(
            [
                "remote", "set-url", "origin",
                fixture.root.appending(path: "missing.git").path
            ],
            in: fixture.clone
        )
        try await git(["remote", "set-head", "origin", "-d"], in: fixture.clone)
        let result = try await sweep(fixture)
        #expect(result == WorktreeSweep())
        #expect(try await branchExists(fixture))
    }

    @Test func emptyFolderIsRemovedAndNotSweptAgain() async throws {
        let fixture = try await fixture()
        let folder = fixture.paths.worktree(for: repository.id, issue: 7)
        try FileManager.default.createDirectory(
            at: folder,
            withIntermediateDirectories: true
        )
        let result = try await sweep(fixture)
        #expect(result.removed == [7])
        #expect(!FileManager.default.fileExists(atPath: folder.path))
        #expect(try await sweep(fixture) == WorktreeSweep())
    }

    @Test func folderWithFilesIsKept() async throws {
        let fixture = try await fixture()
        let folder = fixture.paths.worktree(for: repository.id, issue: 7)
        try FileManager.default.createDirectory(
            at: folder,
            withIntermediateDirectories: true
        )
        try write("notes.txt", "x", in: folder)
        let result = try await sweep(fixture)
        #expect(result.kept == [7])
        #expect(
            FileManager.default.fileExists(
                atPath: folder.appending(path: "notes.txt").path
            )
        )
    }
}
