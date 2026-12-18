import Foundation

/// The screenshot sample: Fieldnote and fieldnote-sync, issues #131 to #152.
@MainActor
public enum DemoData {
    /// Tue 16 Dec 2026, 09:43:04 UTC.
    public static let now = Date(timeIntervalSince1970: 1_797_414_184)

    public static let fieldnote = Repository(
        id: "northwind-labs/Fieldnote",
        owner: "northwind-labs",
        name: "Fieldnote",
        isPrivate: false,
        defaultBranch: "main"
    )

    public static let fieldnoteSync = Repository(
        id: "northwind-labs/fieldnote-sync",
        owner: "northwind-labs",
        name: "fieldnote-sync",
        isPrivate: true,
        defaultBranch: "main"
    )

    public static let projectManager = Repository(
        id: "northwind-labs/ProjectManager",
        owner: "northwind-labs",
        name: "ProjectManager",
        isPrivate: true,
        defaultBranch: "main"
    )

    public static func workspace() -> Workspace {
        return Workspace(
            account: "sam-rivera",
            connection: .online,
            repositories: [fieldnote, fieldnoteSync],
            issues: issues(),
            pullRequests: pullRequests(),
            comments: comments(),
            runs: runs(),
            logs: logs(),
            settings: AppSettings(
                repositories: [
                    demoSettings(for: fieldnote),
                    demoSettings(for: fieldnoteSync)
                ]
            ),
            coordinator: coordinator(),
            history: history(),
            questions: [codeQuestion],
            isPaused: false,
            syncedRepositories: [fieldnote.id, fieldnoteSync.id]
        )
    }

    private static func demoSettings(
        for repository: Repository
    ) -> RepositorySettings {
        var settings = RepositorySettings.defaults(for: repository.id)
        settings.localPath =
            NSHomeDirectory() + "/Developer/" + repository.name
        return settings
    }

    /// Stable ids, so previews and snapshots do not change between runs.
    public static func uuid(_ number: UInt8) -> UUID {
        UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, number))
    }

    public static func ago(minutes: Double) -> Date {
        now.addingTimeInterval(-minutes * 60)
    }

    public static func githubURL(_ path: String) -> URL {
        URL(string: "https://github.com/" + path) ?? URL(filePath: "/")
    }
}
