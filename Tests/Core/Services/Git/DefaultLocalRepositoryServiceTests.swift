import Foundation
import Testing
@testable import ProjectManager

struct DefaultLocalRepositoryServiceTests {
    nonisolated private static let cases: [(String, String?)] = [
        ("git@github.com:o/n.git", "o/n"),
        ("ssh://git@github.com/o/n.git", "o/n"),
        ("ssh://git@github.com/o/n", "o/n"),
        ("https://github.com/o/n.git", "o/n"),
        ("https://github.com/o/n", "o/n"),
        ("https://github.com/o/n/", "o/n"),
        ("https://github.com/o/n.git/", "o/n"),
        ("https://user@github.com/o/n", "o/n"),
        ("git://github.com/o/n.git", "o/n"),
        ("git@gitlab.com:o/n.git", nil),
        ("https://example.com/o/n", nil),
        ("https://github.com/o", nil),
        ("https://github.com/o/n/extra", nil),
        ("nonsense", nil)
    ]

    @Test(arguments: cases)
    func parsesRemote(url: String, expected: String?) {
        #expect(
            DefaultLocalRepositoryService.gitHubID(fromRemote: url)
                == expected
        )
    }

    private func make(
        _ outputs: [String: String],
        topLevel: ProcessOutput? = nil
    ) -> DefaultLocalRepositoryService {
        var scripted: [String: ProcessOutput] = [
            "git -C /f rev-parse --show-toplevel": topLevel
                ?? ProcessOutput(status: 0, stdout: "/f\n", stderr: "")
        ]
        for (key, value) in outputs {
            scripted["git -C /f \(key)"] = ProcessOutput(
                status: 0,
                stdout: value,
                stderr: ""
            )
        }
        return DefaultLocalRepositoryService(
            runner: MockProcessRunner(outputs: scripted),
            locator: MockExecutableLocator()
        )
    }

    private let folder = URL(filePath: "/f")

    @Test func prefersOrigin() async throws {
        let found = try await make([
            "remote": "upstream\norigin\n",
            "remote get-url origin": "git@github.com:a/b.git\n",
            "remote get-url upstream": "git@github.com:c/d.git\n"
        ]).inspect(folder)
        #expect(found.gitHubID == "a/b")
        #expect(found.root.path == "/f")
    }

    @Test func fallsBackToUpstreamWhenOriginIsNotGitHub() async throws {
        let found = try await make([
            "remote": "origin\nupstream\n",
            "remote get-url origin": "git@gitlab.com:a/b.git\n",
            "remote get-url upstream": "https://github.com/c/d\n"
        ]).inspect(folder)
        #expect(found.gitHubID == "c/d")
    }

    @Test func noRemoteThrows() async {
        let service = make(["remote": ""])
        await #expect(throws: LocalRepositoryError.noGitHubRemote) {
            try await service.inspect(folder)
        }
    }

    @Test func notARepositoryThrows() async {
        let service = make(
            [:],
            topLevel: ProcessOutput(status: 128, stdout: "", stderr: "x")
        )
        await #expect(throws: LocalRepositoryError.notARepository) {
            try await service.inspect(folder)
        }
    }
}
