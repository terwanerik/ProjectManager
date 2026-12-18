import Foundation
import OSLog

/// One `git worktree` per issue, added from the repository's local folder.
public actor DefaultWorktreeService: WorktreeService {
    private let runner: any ProcessRunner
    private let locator: any ExecutableLocator
    private let paths: AppPaths
    private let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "App",
        category: "DefaultWorktreeService"
    )

    /// The part of a DerivedData folder's `info.plist` that is read.
    private nonisolated struct DerivedDataInfo: Decodable {
        let workspacePath: String

        private enum CodingKeys: String, CodingKey {
            case workspacePath = "WorkspacePath"
        }
    }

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

    public func cleanUp(
        _ repository: Repository,
        clone: URL,
        issue: Int,
        branch: String,
        mergedHead: String
    ) async throws(WorktreeError) {
        let gitDir = try await git(
            ["rev-parse", "--git-dir"],
            in: clone,
            allowFailure: true
        )
        guard gitDir.status == 0 else { throw .notARepository }
        let worktree = paths.worktree(for: repository.id, issue: issue)
        try await ensureCommit(mergedHead, in: clone)
        if FileManager.default.fileExists(
            atPath: worktree.appending(path: ".git").path
        ) {
            try await removeMerged(
                worktree,
                clone: clone,
                mergedHead: mergedHead
            )
        }
        // The worktree is gone: log failures and carry on.
        await attempt(["worktree", "prune"], in: clone)
        await deleteBranch(branch, mergedHead: mergedHead, in: clone)
        await attempt(["fetch", "--prune", "origin"], in: clone)
        deleteSettingsFile(of: worktree)
        deleteDerivedData(of: worktree)
    }

    // MARK: Cleanup

    /// Commits added to the pull request on GitHub may not exist locally.
    private func ensureCommit(
        _ sha: String,
        in clone: URL
    ) async throws(WorktreeError) {
        let found = try await git(
            ["cat-file", "-e", "\(sha)^{commit}"],
            in: clone,
            allowFailure: true
        )
        guard found.status != 0 else { return }
        try await git(
            ["fetch", "origin", sha],
            in: clone,
            allowFailure: true
        )
    }

    private func removeMerged(
        _ worktree: URL,
        clone: URL,
        mergedHead: String
    ) async throws(WorktreeError) {
        let status = try await git(["status", "--porcelain"], in: worktree)
        guard
            status.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
                .isEmpty
        else { throw .unpushedWork }
        let ancestor = try await git(
            ["merge-base", "--is-ancestor", "HEAD", mergedHead],
            in: worktree,
            allowFailure: true
        )
        guard ancestor.status == 0 else { throw .unpushedWork }
        try await git(
            ["worktree", "remove", "--force", worktree.path],
            in: clone
        )
    }

    private func attempt(_ arguments: [String], in directory: URL) async {
        do {
            try await git(arguments, in: directory)
        } catch {
            logger.error("Cleanup failed: \(error.localizedDescription)")
        }
    }

    /// Only the app's own branches, and only when fully merged.
    private func deleteBranch(
        _ branch: String,
        mergedHead: String,
        in clone: URL
    ) async {
        guard branch.hasPrefix(IssueBranch.prefix) else { return }
        let reference = "refs/heads/\(branch)"
        do {
            let exists = try await git(
                ["rev-parse", "--verify", "--quiet", reference],
                in: clone,
                allowFailure: true
            )
            guard exists.status == 0 else { return }
            let merged = try await git(
                ["merge-base", "--is-ancestor", reference, mergedHead],
                in: clone,
                allowFailure: true
            )
            guard merged.status == 0 else {
                logger.info("Keeping \(branch): it has unmerged commits")
                return
            }
            try await git(["branch", "-D", branch], in: clone)
        } catch {
            logger.error("Branch delete: \(error.localizedDescription)")
        }
    }

    private func deleteSettingsFile(of worktree: URL) {
        let file = paths.settingsFile(forWorktree: worktree)
        guard FileManager.default.fileExists(atPath: file.path) else { return }
        delete(file)
    }

    private func deleteDerivedData(of worktree: URL) {
        let root = paths.derivedData
        guard FileManager.default.fileExists(atPath: root.path) else { return }
        do {
            let folders = try FileManager.default.contentsOfDirectory(
                at: root,
                includingPropertiesForKeys: nil,
                options: .skipsHiddenFiles
            )
            for folder in folders where isBuild(of: worktree, in: folder) {
                delete(folder)
            }
        } catch {
            logger.error("DerivedData: \(error.localizedDescription)")
        }
    }

    private func isBuild(of worktree: URL, in folder: URL) -> Bool {
        let plist = folder.appending(path: "info.plist")
        guard FileManager.default.fileExists(atPath: plist.path) else {
            return false
        }
        do {
            let info = try PropertyListDecoder().decode(
                DerivedDataInfo.self,
                from: Data(contentsOf: plist)
            )
            return info.workspacePath == worktree.path
                || info.workspacePath.hasPrefix(worktree.path + "/")
        } catch {
            logger.error("info.plist: \(error.localizedDescription)")
            return false
        }
    }

    private func delete(_ url: URL) {
        do {
            try FileManager.default.removeItem(at: url)
        } catch {
            logger.error("Remove failed: \(error.localizedDescription)")
        }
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
