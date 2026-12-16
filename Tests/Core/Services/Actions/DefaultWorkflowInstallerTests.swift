import Foundation
import Testing
@testable import ProjectManager

struct DefaultWorkflowInstallerTests {
    private let repo = Repository(
        id: "o/r",
        owner: "o",
        name: "r",
        isPrivate: false,
        defaultBranch: "main"
    )

    @Test func opensOnePullRequestInOrder() async throws {
        let github = MockGitHubService()
        let installer = DefaultWorkflowInstaller(github: github)
        let url = try await installer.install(
            ["b.yml": "B", "a.yml": "A"],
            in: repo
        )
        #expect(url == URL(string: "https://github.com/o/r/pull/1"))
        let calls = await github.calls
        #expect(
            calls == [
                "defaultBranch o/r",
                "createBranch o/r pm/workflows base-sha",
                "fileSHA o/r pm/workflows a.yml",
                "putFile o/r pm/workflows a.yml",
                "fileSHA o/r pm/workflows b.yml",
                "putFile o/r pm/workflows b.yml",
                "openPullRequest o/r pm/workflows -> main"
            ]
        )
    }

    @Test func notFoundOnWriteMeansWorkflowScope() async {
        let github = MockGitHubService()
        await github.setPutFileError(.notFound)
        let installer = DefaultWorkflowInstaller(github: github)
        await #expect(throws: GitHubError.workflowScopeMissing) {
            try await installer.install(["a.yml": "A"], in: repo)
        }
        let calls = await github.calls
        #expect(!calls.contains { $0.hasPrefix("openPullRequest") })
    }

    @Test func failureStopsTheFlow() async {
        let github = MockGitHubService()
        await github.setError(.offline)
        let installer = DefaultWorkflowInstaller(github: github)
        await #expect(throws: GitHubError.offline) {
            try await installer.install(["a.yml": "A"], in: repo)
        }
        #expect(await github.calls == ["defaultBranch o/r"])
    }
}
