import Foundation

nonisolated public struct AppPaths: Sendable {
    public let root: URL

    public init(root: URL) {
        self.root = root
    }

    public static let standard = AppPaths(
        root: URL.applicationSupportDirectory.appending(
            path: "Project Manager",
            directoryHint: .isDirectory
        )
    )

    public var settings: URL { root.appending(path: "settings.json") }

    public var proposedSettings: URL {
        root.appending(path: "settings.proposed.json")
    }

    /// Scripts the agent may run but can't edit; outside every worktree.
    public var bin: URL {
        root.appending(path: "bin", directoryHint: .isDirectory)
    }

    /// Downloaded archives shared by all repositories.
    public var cache: URL {
        root.appending(path: "cache", directoryHint: .isDirectory)
    }

    /// The `.command` script that opens the Coordinator in Terminal.
    public func coordinatorScript(for repository: Repository) -> URL {
        root.appending(path: "coordinator", directoryHint: .isDirectory)
            .appending(
                path: "\(repository.owner)-\(repository.name).command"
            )
    }

    public var runs: URL { root.appending(path: "runs.json") }

    public func worktree(for repositoryID: String, issue: Int) -> URL {
        folder("worktrees", repositoryID)
            .appending(path: String(issue), directoryHint: .isDirectory)
    }

    public func memory(for repositoryID: String) -> URL {
        folder("memory", repositoryID)
    }

    public func runner(for repositoryID: String) -> URL {
        folder("runner", repositoryID)
    }

    /// "owner/name" becomes two path components.
    private func folder(_ top: String, _ repositoryID: String) -> URL {
        repositoryID.split(separator: "/").reduce(
            root.appending(path: top, directoryHint: .isDirectory)
        ) { $0.appending(path: String($1), directoryHint: .isDirectory) }
    }
}
