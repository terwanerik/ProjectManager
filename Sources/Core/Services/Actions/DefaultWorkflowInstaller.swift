import Foundation

public actor DefaultWorkflowInstaller: WorkflowInstaller {
    public static let branch = "pm/workflows"

    private let github: any GitHubService

    public init(github: any GitHubService) {
        self.github = github
    }

    public func install(
        _ files: [String: String],
        in repository: Repository
    ) async throws(GitHubError) -> URL {
        let head = try await github.defaultBranch(of: repository)
        try await github.createBranch(
            Self.branch,
            at: head.sha,
            in: repository
        )
        for path in files.keys.sorted() {
            guard let contents = files[path] else { continue }
            let sha = try await github.fileSHA(
                path,
                branch: Self.branch,
                in: repository
            )
            do throws(GitHubError) {
                try await github.putFile(
                    path,
                    contents: contents,
                    message: "Update Project Manager workflows",
                    branch: Self.branch,
                    sha: sha,
                    in: repository
                )
            } catch .notFound {
                // The repository and branch exist, so 404 means no scope.
                throw .workflowScopeMissing
            }
        }
        let list = files.keys.sorted().map { "- `\($0)`" }
            .joined(separator: "\n")
        let body = """
            Project Manager generated these workflows:

            \(list)

            Each job runs a verifier agent on the self-hosted runner. \
            Merging this pull request is your approval to run them.

            🤖 Opened by Project Manager
            """
        return try await github.openPullRequest(
            title: "Project Manager workflows",
            body: body,
            head: Self.branch,
            base: head.name,
            in: repository
        )
    }
}
