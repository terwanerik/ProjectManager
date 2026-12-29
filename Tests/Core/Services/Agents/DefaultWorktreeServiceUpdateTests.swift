import Foundation
import Testing
@testable import ProjectManager

/// Real git: whether a worktree can move depends on its history and tree.
struct DefaultWorktreeServiceUpdateTests {
    private let repository = Repository(
        id: "o/n",
        owner: "o",
        name: "n",
        isPrivate: false,
        defaultBranch: "main"
    )

    private struct Fixture {
        let clone: URL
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
        in directory: URL
    ) async throws -> String {
        let output = try await DefaultProcessRunner().run(
            URL(filePath: "/usr/bin/git"),
            arguments: arguments,
            directory: directory,
            environment: Self.environment,
            stdin: nil
        )
        #expect(output.status == 0, "git \(arguments): \(output.stderr)")
        return output.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func write(_ name: String, _ text: String, in url: URL) throws {
        try text.write(
            to: url.appending(path: name),
            atomically: true,
            encoding: .utf8
        )
    }

    private func commit(
        _ name: String,
        _ text: String,
        in directory: URL
    ) async throws {
        try write(name, text, in: directory)
        try await git(["add", "."], in: directory)
        try await git(["commit", "-m", "change \(name)"], in: directory)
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
        try await commit("base.txt", "base", in: clone)
        try await git(["push", "-u", "origin", "main"], in: clone)
        return Fixture(
            clone: clone,
            service: DefaultWorktreeService(
                runner: DefaultProcessRunner(),
                locator: MockExecutableLocator(),
                paths: AppPaths(root: root.appending(path: "app"))
            )
        )
    }

    private func prepare(
        _ fixture: Fixture,
        base: String = "main"
    ) async throws -> URL {
        try await fixture.service.prepare(
            repository,
            clone: fixture.clone,
            issue: 7,
            branch: "pm/issue-7",
            base: base
        )
    }

    private func advanceMain(
        _ fixture: Fixture,
        file: String = "main.txt"
    ) async throws {
        try await commit(file, "moved", in: fixture.clone)
        try await git(["push", "origin", "main"], in: fixture.clone)
    }

    /// A commit on `origin/pm/issue-7` that the worktree has not seen.
    private func pushToIssueBranch(_ fixture: Fixture) async throws {
        try await git(["checkout", "-b", "other", "main"], in: fixture.clone)
        try await commit("remote.txt", "x", in: fixture.clone)
        try await git(
            ["push", "origin", "other:pm/issue-7"],
            in: fixture.clone
        )
        try await git(["checkout", "main"], in: fixture.clone)
    }

    private func revision(
        _ reference: String,
        in directory: URL
    ) async throws -> String {
        try await git(["rev-parse", reference], in: directory)
    }

    @Test func branchWithoutCommitsMovesToTheNewBase() async throws {
        let fixture = try await fixture()
        let worktree = try await prepare(fixture)
        try await advanceMain(fixture)
        _ = try await prepare(fixture)
        let head = try await revision("HEAD", in: worktree)
        let main = try await revision("origin/main", in: worktree)
        #expect(head == main)
    }

    @Test func branchWithoutCommitsMovesBackToTheParent() async throws {
        let fixture = try await fixture()
        try await git(["push", "origin", "main:pm/issue-3"], in: fixture.clone)
        try await advanceMain(fixture)
        let worktree = try await prepare(fixture)
        _ = try await prepare(fixture, base: "pm/issue-3")
        let head = try await revision("HEAD", in: worktree)
        let parent = try await revision("origin/pm/issue-3", in: worktree)
        #expect(head == parent)
    }

    @Test func branchFastForwardsToItsRemote() async throws {
        let fixture = try await fixture()
        let worktree = try await prepare(fixture)
        try await pushToIssueBranch(fixture)
        _ = try await prepare(fixture)
        let head = try await revision("HEAD", in: worktree)
        let remote = try await revision("origin/pm/issue-7", in: worktree)
        #expect(head == remote)
    }

    @Test func unpushedCommitIsLeftAlone() async throws {
        let fixture = try await fixture()
        let worktree = try await prepare(fixture)
        try await commit("own.txt", "x", in: worktree)
        let before = try await revision("HEAD", in: worktree)
        try await advanceMain(fixture)
        _ = try await prepare(fixture)
        #expect(try await revision("HEAD", in: worktree) == before)
    }

    @Test func divergedBranchIsLeftAlone() async throws {
        let fixture = try await fixture()
        let worktree = try await prepare(fixture)
        try await commit("own.txt", "x", in: worktree)
        let before = try await revision("HEAD", in: worktree)
        try await pushToIssueBranch(fixture)
        _ = try await prepare(fixture)
        #expect(try await revision("HEAD", in: worktree) == before)
    }

    @Test func uncommittedEditIsKept() async throws {
        let fixture = try await fixture()
        let worktree = try await prepare(fixture)
        let before = try await revision("HEAD", in: worktree)
        try write("base.txt", "edited", in: worktree)
        try await advanceMain(fixture, file: "base.txt")
        _ = try await prepare(fixture)
        #expect(try await revision("HEAD", in: worktree) == before)
        let text = try String(
            contentsOf: worktree.appending(path: "base.txt"),
            encoding: .utf8
        )
        #expect(text == "edited")
    }
}
