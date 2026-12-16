import Foundation

/// The screenshot sample: TabBook and Commons, issues #131 to #152.
@MainActor
public enum DemoData {
    /// Tue 16 Dec 2026, 09:43:04 UTC.
    public static let now = Date(timeIntervalSince1970: 1_797_414_184)

    public static let tabBook = Repository(
        id: "terwanerik/TabBook",
        owner: "terwanerik",
        name: "TabBook",
        isPrivate: false,
        defaultBranch: "main"
    )

    public static let commons = Repository(
        id: "terwanerik/Commons",
        owner: "terwanerik",
        name: "Commons",
        isPrivate: true,
        defaultBranch: "main"
    )

    public static let projectManager = Repository(
        id: "terwanerik/ProjectManager",
        owner: "terwanerik",
        name: "ProjectManager",
        isPrivate: true,
        defaultBranch: "main"
    )

    public static func workspace() -> Workspace {
        return Workspace(
            account: "terwanerik",
            connection: .online,
            repositories: [tabBook, commons],
            available: [projectManager],
            issues: issues(),
            pullRequests: pullRequests(),
            comments: comments(),
            runs: runs(),
            logs: logs(),
            workflowRuns: workflowRuns(),
            workflows: workflows(),
            runnerStates: [tabBook.id: .idle, commons.id: .offline],
            settings: AppSettings(
                repositories: [
                    .defaults(for: tabBook.id),
                    .defaults(for: commons.id)
                ]
            ),
            coordinator: coordinator(),
            history: history(),
            questions: [codeQuestion],
            isPaused: false
        )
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
