import Foundation

nonisolated public struct AppPaths: Sendable {
    public let root: URL

    public let derivedData: URL

    /// `derivedData` defaults to a folder under `root`, so tests never
    /// touch Xcode's real one.
    public init(root: URL, derivedData: URL? = nil) {
        self.root = root
        self.derivedData = derivedData ?? root.appending(
            path: "DerivedData",
            directoryHint: .isDirectory
        )
    }

    public static let standard = AppPaths(
        root: URL.applicationSupportDirectory.appending(
            path: "Project Manager",
            directoryHint: .isDirectory
        ),
        derivedData: URL.libraryDirectory.appending(
            path: "Developer/Xcode/DerivedData",
            directoryHint: .isDirectory
        )
    )

    public var settings: URL { root.appending(path: "settings.json") }

    public var proposedSettings: URL {
        root.appending(path: "settings.proposed.json")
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

    /// The permission settings file that sits beside a worktree.
    public func settingsFile(forWorktree worktree: URL) -> URL {
        worktree.deletingLastPathComponent()
            .appending(path: "\(worktree.lastPathComponent).settings.json")
    }

    public func memory(for repositoryID: String) -> URL {
        folder("memory", repositoryID)
    }

    /// "owner/name" becomes two path components.
    private func folder(
        _ top: String,
        _ repositoryID: String
    ) -> URL {
        repositoryID.split(separator: "/").reduce(
            root.appending(path: top, directoryHint: .isDirectory)
        ) { $0.appending(path: String($1), directoryHint: .isDirectory) }
    }
}
