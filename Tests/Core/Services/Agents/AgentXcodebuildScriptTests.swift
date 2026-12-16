import Foundation
import Testing

/// Every case here must be refused before the script reaches xcodebuild.
struct AgentXcodebuildScriptTests {
    private static let script = URL(filePath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent()
        .appending(path: "Sources/Resources/AgentScripts")
        .appending(path: "agent-xcodebuild.sh")

    /// Runs the script in an empty folder prepared by `setUp`.
    private func run(
        _ arguments: [String],
        setUp: (URL) throws -> Void = { _ in }
    ) throws -> (status: Int32, output: String) {
        let folder = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(
            at: folder,
            withIntermediateDirectories: true
        )
        defer { try? FileManager.default.removeItem(at: folder) }
        try setUp(folder)
        let process = Process()
        process.executableURL = URL(filePath: "/bin/zsh")
        process.arguments = [Self.script.path] + arguments
        process.currentDirectoryURL = folder
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        try process.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (
            process.terminationStatus,
            String(decoding: data, as: UTF8.self)
        )
    }

    private func project(
        _ file: String,
        containing text: String
    ) -> (URL) throws -> Void {
        { folder in
            let bundle = folder.appending(path: "A.xcodeproj")
            try FileManager.default.createDirectory(
                at: bundle,
                withIntermediateDirectories: true
            )
            try text.write(
                to: bundle.appending(path: file),
                atomically: true,
                encoding: .utf8
            )
        }
    }

    @Test func printsUsageWithoutArguments() throws {
        let result = try run([])
        #expect(result.status == 2)
        #expect(result.output.contains("Usage"))
    }

    @Test func refusesAnUnknownArgument() throws {
        let result = try run(["build", "-scheme", "A", "--evil"])
        #expect(result.status == 2)
        #expect(result.output.contains("rejected argument"))
    }

    @Test func refusesAProjectWithAShellScriptPhase() throws {
        let result = try run(
            ["build", "-scheme", "A"],
            setUp: project(
                "project.pbxproj",
                containing: "PBXShellScriptBuildPhase"
            )
        )
        #expect(result.status == 3)
    }

    @Test func refusesAnXcprojWithAShellScript() throws {
        let result = try run(
            ["build", "-scheme", "A"],
            setUp: project(
                "project.xcproj",
                containing: #""kind": "shell-script""#
            )
        )
        #expect(result.status == 3)
    }

    @Test func refusesAPackageWithPlugins() throws {
        let result = try run(["build", "-scheme", "A"]) { folder in
            try "let p = Package(plugins: [])".write(
                to: folder.appending(path: "Package.swift"),
                atomically: true,
                encoding: .utf8
            )
        }
        #expect(result.status == 3)
    }
}
