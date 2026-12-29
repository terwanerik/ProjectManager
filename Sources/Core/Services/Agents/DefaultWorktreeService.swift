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
        branch: String,
        base: String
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
            try await update(worktree, branch: branch, base: base)
            return worktree
        }
        try createFolder(worktree.deletingLastPathComponent())
        try await addWorktree(
            at: worktree,
            branch: branch,
            base: base,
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

    public func sweep(
        _ repository: Repository,
        clone: URL,
        keeping issues: Set<Int>
    ) async throws(WorktreeError) -> WorktreeSweep {
        let gitDir = try await git(
            ["rev-parse", "--git-dir"],
            in: clone,
            allowFailure: true
        )
        guard gitDir.status == 0 else { throw .notARepository }
        await attempt(["fetch", "--prune", "origin"], in: clone)
        let head = try await git(
            ["symbolic-ref", "--short", "refs/remotes/origin/HEAD"],
            in: clone,
            allowFailure: true
        )
        let base = head.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
        guard head.status == 0, !base.isEmpty else {
            logger.error(
                """
                Sweep \(repository.id, privacy: .public): \
                unknown base branch, removing nothing
                """
            )
            return WorktreeSweep()
        }
        let tree = try await git(["rev-parse", "\(base)^{tree}"], in: clone)
        let baseTree = tree.stdout
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let candidates = try await sweepCandidates(
            repository,
            clone: clone
        ).subtracting(issues).sorted()
        var result = WorktreeSweep()
        for number in candidates {
            do {
                let isRemoved = try await sweepIssue(
                    number,
                    repository: repository,
                    clone: clone,
                    base: base,
                    baseTree: baseTree
                )
                if isRemoved {
                    result.removed.append(number)
                } else {
                    result.kept.append(number)
                }
            } catch {
                logger.error(
                    """
                    Sweep #\(number, privacy: .public) in \
                    \(repository.id, privacy: .public) failed: \
                    \(error.localizedDescription, privacy: .public)
                    """
                )
                result.kept.append(number)
            }
        }
        if !result.removed.isEmpty {
            await attempt(["worktree", "prune"], in: clone)
        }
        logger.info(
            """
            Sweep \(repository.id, privacy: .public) against \
            \(base, privacy: .public): \
            removed \(result.removed.count, privacy: .public), \
            kept \(result.kept.count, privacy: .public)
            """
        )
        return result
    }

    // MARK: Sweep

    private func sweepCandidates(
        _ repository: Repository,
        clone: URL
    ) async throws(WorktreeError) -> Set<Int> {
        var numbers: Set<Int> = []
        let branches = try await git(
            [
                "for-each-ref", "--format=%(refname:short)",
                "refs/heads/pm/"
            ],
            in: clone,
            allowFailure: true
        )
        for line in branches.stdout.split(separator: "\n") {
            let name = line.trimmingCharacters(in: .whitespaces)
            guard name.hasPrefix(IssueBranch.prefix) else { continue }
            if let number = Int(name.dropFirst(IssueBranch.prefix.count)) {
                numbers.insert(number)
            }
        }
        let folder = paths.worktree(for: repository.id, issue: 0)
            .deletingLastPathComponent()
        for child in try children(of: folder) {
            let name = child.lastPathComponent
            if name.hasSuffix(".settings.json") {
                if let number = Int(name.dropLast(".settings.json".count)) {
                    numbers.insert(number)
                }
                continue
            }
            var isDirectory: ObjCBool = false
            _ = FileManager.default.fileExists(
                atPath: child.path,
                isDirectory: &isDirectory
            )
            if isDirectory.boolValue, let number = Int(name) {
                numbers.insert(number)
            }
        }
        return numbers
    }

    /// True when everything of the issue was removed, false when kept.
    private func sweepIssue(
        _ number: Int,
        repository: Repository,
        clone: URL,
        base: String,
        baseTree: String
    ) async throws(WorktreeError) -> Bool {
        let worktree = paths.worktree(for: repository.id, issue: number)
        let branch = IssueBranch.name(for: number)
        if FileManager.default.fileExists(
            atPath: worktree.appending(path: ".git").path
        ) {
            let status = try await git(["status", "--porcelain"], in: worktree)
            guard
                status.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
                    .isEmpty
            else {
                logger.info(
                    """
                    Keeping #\(number, privacy: .public): \
                    uncommitted changes in the worktree
                    """
                )
                return false
            }
            guard
                try await isOnBase(
                    "HEAD",
                    base: base,
                    baseTree: baseTree,
                    in: worktree
                )
            else {
                logger.info(
                    """
                    Keeping #\(number, privacy: .public): worktree work \
                    is not on \(base, privacy: .public)
                    """
                )
                return false
            }
            try await git(
                ["worktree", "remove", "--force", worktree.path],
                in: clone
            )
        }
        let exists = try await git(
            ["rev-parse", "--verify", "--quiet", "refs/heads/\(branch)"],
            in: clone,
            allowFailure: true
        )
        if exists.status == 0 {
            guard
                try await isOnBase(
                    branch,
                    base: base,
                    baseTree: baseTree,
                    in: clone
                )
            else {
                logger.info(
                    """
                    Keeping #\(number, privacy: .public): \
                    \(branch, privacy: .public) is not on \
                    \(base, privacy: .public)
                    """
                )
                return false
            }
            try await git(["branch", "-D", branch], in: clone)
        }
        if FileManager.default.fileExists(atPath: worktree.path) {
            let isEmpty: Bool
            do {
                isEmpty = try FileManager.default
                    .contentsOfDirectory(atPath: worktree.path).isEmpty
            } catch {
                logger.error(
                    """
                    Sweep #\(number, privacy: .public): cannot list \
                    \(worktree.path, privacy: .public): \
                    \(error.localizedDescription, privacy: .public)
                    """
                )
                return false
            }
            guard isEmpty else {
                logger.info(
                    """
                    Keeping #\(number, privacy: .public): folder \
                    \(worktree.path, privacy: .public) has files but \
                    no checkout
                    """
                )
                return false
            }
            delete(worktree)
        }
        deleteSettingsFile(of: worktree)
        deleteDerivedData(of: worktree)
        logger.info(
            """
            Swept #\(number, privacy: .public) in \
            \(repository.id, privacy: .public)
            """
        )
        return true
    }

    /// Merging `reference` into `base` changes nothing: the tree is equal.
    private func isOnBase(
        _ reference: String,
        base: String,
        baseTree: String,
        in directory: URL
    ) async throws(WorktreeError) -> Bool {
        let merge = try await git(
            ["merge-tree", "--write-tree", base, reference],
            in: directory,
            allowFailure: true
        )
        guard merge.status == 0 else { return false }
        let first = merge.stdout.split(separator: "\n").first.map(String.init)
        return first?.trimmingCharacters(in: .whitespaces) == baseTree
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
        base: String,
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
                    worktree.path, "origin/\(base)"
                ],
                in: clone
            )
        }
    }

    /// Brings an existing worktree up to date where that needs no merge
    /// commit: a fast-forward to `origin/<branch>`, or, while the branch is
    /// not on origin and has no commits of its own, a move to
    /// `origin/<base>`. Anything else is left for the agent to merge. Git
    /// refusing, for example over uncommitted changes, is only logged.
    private func update(
        _ worktree: URL,
        branch: String,
        base: String
    ) async throws(WorktreeError) {
        let head = try await git(
            ["symbolic-ref", "--quiet", "--short", "HEAD"],
            in: worktree,
            allowFailure: true
        )
        let current = head.stdout
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard head.status == 0, current == branch else {
            logger.info(
                "Not updating: \(branch, privacy: .public) is not checked out"
            )
            return
        }
        let probe = try await git(
            [
                "rev-parse", "--verify", "--quiet",
                "refs/remotes/origin/\(branch)"
            ],
            in: worktree,
            allowFailure: true
        )
        let arguments: [String]
        if probe.status == 0 {
            arguments = [
                "merge", "--ff-only", "--no-autostash", "origin/\(branch)"
            ]
        } else {
            let own = try await git(
                ["rev-list", "--count", "HEAD", "--not", "--remotes=origin"],
                in: worktree,
                allowFailure: true
            )
            let count = own.stdout
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard own.status == 0, Int(count) == 0 else { return }
            arguments = ["reset", "--keep", "origin/\(base)"]
        }
        let result = try await git(
            arguments,
            in: worktree,
            allowFailure: true
        )
        guard result.status != 0 else { return }
        let message = result.stderr
            .trimmingCharacters(in: .whitespacesAndNewlines)
        logger.error(
            "Update of \(branch, privacy: .public) failed: \(message)"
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
