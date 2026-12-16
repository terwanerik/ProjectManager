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

struct VerifyCommandDetectionTests {
    private let listing = """
    {"project":{"name":"App","schemes":["Other","App"]}}
    """

    @Test func workspaceBeatsProject() {
        let flag = DefaultLocalRepositoryService.buildFlag(
            in: ["App.xcodeproj", "App.xcworkspace", "Package.swift"]
        )
        #expect(flag?.option == "-workspace")
        #expect(flag?.name == "App.xcworkspace")
    }

    @Test func projectWithoutWorkspace() {
        let flag = DefaultLocalRepositoryService.buildFlag(
            in: ["App.xcodeproj"]
        )
        #expect(flag?.option == "-project")
    }

    @Test func schemeNamedLikeTheBaseWins() {
        let commands = DefaultLocalRepositoryService.commands(
            flag: ("-project", "App.xcodeproj"),
            schemes: DefaultLocalRepositoryService.schemes(fromList: listing)
        )
        #expect(
            commands.build == "xcodebuild -project 'App.xcodeproj' "
                + "-scheme 'App' -destination 'platform=macOS' -quiet build"
        )
        #expect(commands.test.hasSuffix("-quiet test"))
    }

    @Test func firstSchemeWhenNoneMatches() {
        let commands = DefaultLocalRepositoryService.commands(
            flag: ("-workspace", "Big.xcworkspace"),
            schemes: DefaultLocalRepositoryService.schemes(
                fromList: #"{"workspace":{"schemes":["A","B"]}}"#
            )
        )
        #expect(commands.build.contains("-workspace 'Big.xcworkspace'"))
        #expect(commands.build.contains("-scheme 'A'"))
    }

    @Test func packageUsesSwift() throws {
        let commands = try DefaultLocalRepositoryService.packageCommands(
            in: ["Package.swift"]
        )
        #expect(
            commands
                == VerifyCommands(build: "swift build", test: "swift test")
        )
    }

    @Test func nothingMeansNoBuildSystem() {
        #expect(throws: LocalRepositoryError.noBuildSystem) {
            try DefaultLocalRepositoryService.packageCommands(in: ["a.txt"])
        }
    }

    @Test func detectsThroughTheRunner() async throws {
        let folder = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(
            at: folder.appending(path: "App.xcodeproj"),
            withIntermediateDirectories: true
        )
        defer {
            do {
                try FileManager.default.removeItem(at: folder)
            } catch {
                Issue.record("Cleanup failed: \(error)")
            }
        }
        let runner = MockProcessRunner(
            outputs: [
                "xcodebuild -list -json -project App.xcodeproj":
                    ProcessOutput(status: 0, stdout: listing, stderr: "")
            ]
        )
        let service = DefaultLocalRepositoryService(
            runner: runner,
            locator: MockExecutableLocator()
        )
        let commands = try await service.detectCommands(in: folder)
        #expect(commands.build.contains("-scheme 'App'"))
    }
}
