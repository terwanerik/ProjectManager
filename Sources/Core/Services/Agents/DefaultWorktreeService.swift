import Foundation

/// One `git worktree` per issue, added from the repository's local folder.
public actor DefaultWorktreeService: WorktreeService {
    private let runner: any ProcessRunner
    private let locator: any ExecutableLocator
    private let paths: AppPaths

    public init(
        runner: any ProcessRunner = DefaultProcessRunner(),
        locator: any ExecutableLocator = DefaultExecutableLocator(),
        paths: AppPaths = .standard
    ) {
        self.runner = runner
        self.locator = locator
        self.paths = paths
    }

    public func prepare(
        _ repository: Repository,
        clone: URL,
        issue: Int,
        branch: String
    ) async throws(WorktreeError) -> URL {
        let worktree = paths.worktree(for: repository.id, issue: issue)
        let fileManager = FileManager.default
        let gitDir = try await git(
            ["rev-parse", "--git-dir"],
            in: clone,
            allowFailure: true
        )
        guard gitDir.status == 0 else { throw .notARepository }
        try await git(["fetch", "--prune", "origin"], in: clone)
        if fileManager.fileExists(
            atPath: worktree.appending(path: ".git").path
        ) {
            return worktree
        }
        try createFolder(worktree.deletingLastPathComponent())
        try await addWorktree(
            at: worktree,
            branch: branch,
            defaultBranch: repository.defaultBranch,
            clone: clone
        )
        return worktree
    }

    public func hasUnpushedWork(
        at url: URL
    ) async throws(WorktreeError) -> Bool {
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw .notFound
        }
        let status = try await git(["status", "--porcelain"], in: url)
        if !status.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
            .isEmpty { return true }
        let upstream = try await git(
            ["rev-parse", "--abbrev-ref", "@{u}"],
            in: url,
            allowFailure: true
        )
        if upstream.status == 0 {
            return try await hasCommits(in: url, beyond: "@{u}")
        }
        // No upstream: compare with origin's default branch.
        let head = try await git(
            ["symbolic-ref", "--short", "refs/remotes/origin/HEAD"],
            in: url,
            allowFailure: true
        )
        let base = head.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
        // Unknown base: assume there is work, never lose it.
        guard head.status == 0, !base.isEmpty else { return true }
        return try await hasCommits(in: url, beyond: base)
    }

    public func remove(
        at url: URL,
        discardingWork: Bool
    ) async throws(WorktreeError) {
        if !discardingWork, try await hasUnpushedWork(at: url) {
            throw .unpushedWork
        }
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw .notFound
        }
        let common = try await git(
            ["rev-parse", "--path-format=absolute", "--git-common-dir"],
            in: url
        )
        let gitDir = common.stdout
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !gitDir.isEmpty else { throw .notARepository }
        try await git(
            ["worktree", "remove", "--force", url.path],
            in: URL(filePath: gitDir).deletingLastPathComponent()
        )
    }

    public func worktrees() async throws(WorktreeError) -> [URL] {
        let root = paths.root.appending(
            path: "worktrees",
            directoryHint: .isDirectory
        )
        var result: [URL] = []
        for owner in try children(of: root) {
            for name in try children(of: owner) {
                // Directories only: `N.settings.json` files sit beside them.
                result += try children(of: name).filter {
                    var isDirectory: ObjCBool = false
                    _ = FileManager.default.fileExists(
                        atPath: $0.path,
                        isDirectory: &isDirectory
                    )
                    return isDirectory.boolValue
                }
            }
        }
        return result
    }

    // MARK: Helpers

    private func addWorktree(
        at worktree: URL,
        branch: String,
        defaultBranch: String,
        clone: URL
    ) async throws(WorktreeError) {
        // Start from the remote branch so a re-prepare keeps the pull
        // request's commits.
        let probe = try await git(
            [
                "rev-parse", "--verify", "--quiet",
                "refs/remotes/origin/\(branch)"
            ],
            in: clone,
            allowFailure: true
        )
        if probe.status == 0 {
            try await git(
                [
                    "worktree", "add", "-B", branch, worktree.path,
                    "origin/\(branch)"
                ],
                in: clone
            )
            try await git(
                ["branch", "--set-upstream-to=origin/\(branch)", branch],
                in: clone
            )
        } else {
            try await git(
                [
                    "worktree", "add", "--no-track", "-B", branch,
                    worktree.path, "origin/\(defaultBranch)"
                ],
                in: clone
            )
        }
    }

    private func hasCommits(
        in directory: URL,
        beyond base: String
    ) async throws(WorktreeError) -> Bool {
        let log = try await git(
            ["log", "\(base)..HEAD", "--oneline"],
            in: directory
        )
        return !log.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
            .isEmpty
    }

    private func children(of url: URL) throws(WorktreeError) -> [URL] {
        guard FileManager.default.fileExists(atPath: url.path) else {
            return []
        }
        do {
            return try FileManager.default.contentsOfDirectory(
                at: url,
                includingPropertiesForKeys: nil,
                options: .skipsHiddenFiles
            )
        } catch {
            throw .gitFailed(error.localizedDescription)
        }
    }

    private func createFolder(_ url: URL) throws(WorktreeError) {
        do {
            try FileManager.default.createDirectory(
                at: url,
                withIntermediateDirectories: true
            )
        } catch {
            throw .gitFailed(error.localizedDescription)
        }
    }

    @discardableResult
    private func git(
        _ arguments: [String],
        in directory: URL?,
        allowFailure: Bool = false
    ) async throws(WorktreeError) -> ProcessOutput {
        let output: ProcessOutput
        do {
            let executable = try await locator.locate("git")
            output = try await runner.run(
                executable,
                arguments: arguments,
                directory: directory,
                environment: nil,
                stdin: nil
            )
        } catch {
            throw .gitFailed(error.localizedDescription)
        }
        if output.status != 0 && !allowFailure {
            let message = output.stderr
                .trimmingCharacters(in: .whitespacesAndNewlines)
            throw .gitFailed(
                message.isEmpty ? "exit \(output.status)" : message
            )
        }
        return output
    }
}
