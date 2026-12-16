import Foundation

/// One clone per repository, one `git worktree` per issue.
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
        issue: Int,
        branch: String
    ) async throws(WorktreeError) -> URL {
        let clone = paths.clone(for: repository.id)
        let worktree = paths.worktree(for: repository.id, issue: issue)
        let fileManager = FileManager.default
        if !fileManager.fileExists(atPath: clone.appending(path: ".git").path) {
            try createFolder(clone.deletingLastPathComponent())
            try await git(
                ["clone", "git@github.com:\(repository.id).git", clone.path],
                in: nil
            )
        }
        try await git(["fetch", "origin"], in: clone)
        if fileManager.fileExists(
            atPath: worktree.appending(path: ".git").path
        ) {
            return worktree
        }
        try createFolder(worktree.deletingLastPathComponent())
        try await git(
            [
                "worktree", "add", "-B", branch, worktree.path,
                "origin/\(repository.defaultBranch)"
            ],
            in: clone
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
        try await git(
            ["worktree", "remove", "--force", url.path],
            in: cloneURL(forWorktree: url)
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

    /// `<root>/worktrees/<owner>/<name>/<issue>` belongs to
    /// `<root>/repos/<owner>/<name>`.
    private func cloneURL(forWorktree url: URL) -> URL {
        let parts = url.standardizedFileURL.pathComponents.suffix(3)
        return paths.clone(
            for: parts.dropLast().joined(separator: "/")
        )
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
