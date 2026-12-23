import Foundation

public actor MockWorktreeService: WorktreeService {
    public var root: URL
    public var existing: [URL]
    public var unpushed: Set<URL>
    public var error: WorktreeError?
    public var sweepResult = WorktreeSweep()
    public private(set) var calls: [String] = []
    /// The base branch of each `prepare` call.
    public private(set) var bases: [String] = []

    public init(
        root: URL = URL(filePath: "/tmp/pm-worktrees"),
        existing: [URL] = [],
        unpushed: Set<URL> = []
    ) {
        self.root = root
        self.existing = existing
        self.unpushed = unpushed
    }

    public func setExisting(_ existing: [URL]) { self.existing = existing }
    public func setUnpushed(_ unpushed: Set<URL>) { self.unpushed = unpushed }
    public func setError(_ error: WorktreeError?) { self.error = error }

    public func setSweepResult(_ result: WorktreeSweep) {
        sweepResult = result
    }

    public func prepare(
        _ repository: Repository,
        clone: URL,
        issue: Int,
        branch: String,
        base: String
    ) async throws(WorktreeError) -> URL {
        calls.append("prepare \(repository.id)#\(issue) \(branch)")
        bases.append(base)
        if let error { throw error }
        let url = root.appending(path: "\(repository.name)/\(issue)")
        if !existing.contains(url) { existing.append(url) }
        return url
    }

    public func hasUnpushedWork(
        at url: URL
    ) async throws(WorktreeError) -> Bool {
        calls.append("hasUnpushedWork \(url.path)")
        if let error { throw error }
        return unpushed.contains(url)
    }

    public func remove(
        at url: URL,
        discardingWork: Bool
    ) async throws(WorktreeError) {
        calls.append("remove \(url.path) \(discardingWork)")
        if let error { throw error }
        guard existing.contains(url) else { throw .notFound }
        if unpushed.contains(url) && !discardingWork { throw .unpushedWork }
        existing.removeAll { $0 == url }
        unpushed.remove(url)
    }

    public func cleanUp(
        _ repository: Repository,
        clone: URL,
        issue: Int,
        branch: String,
        mergedHead: String
    ) async throws(WorktreeError) {
        calls.append(
            "cleanUp \(repository.id)#\(issue) \(branch) "
                + "\(mergedHead) \(clone.path)"
        )
        if let error { throw error }
    }

    public func worktrees() async throws(WorktreeError) -> [URL] {
        calls.append("worktrees")
        if let error { throw error }
        return existing
    }

    public func sweep(
        _ repository: Repository,
        clone: URL,
        keeping issues: Set<Int>
    ) async throws(WorktreeError) -> WorktreeSweep {
        calls.append(
            "sweep \(repository.id) \(clone.path) keeping \(issues.sorted())"
        )
        if let error { throw error }
        return sweepResult
    }
}
