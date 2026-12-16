import Foundation
import Testing
@testable import ProjectManager

struct DefaultExecutableLocatorTests {
    @Test func knownLocationWinsWithoutRunningTheShell() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: true
        )
        defer {
            do {
                try FileManager.default.removeItem(at: directory)
            } catch {
                Testing.Issue.record("Cleanup failed: \(error)")
            }
        }
        let tool = directory.appending(path: "pm-made-up-tool")
        try Data("#!/bin/sh\n".utf8).write(to: tool)
        try FileManager.default.setAttributes(
            [.posixPermissions: 0o755],
            ofItemAtPath: tool.path
        )
        let runner = MockProcessRunner()
        let locator = DefaultExecutableLocator(
            runner: runner,
            knownLocations: ["pm-made-up-tool": [tool.path]]
        )
        let url = try await locator.locate("pm-made-up-tool")
        #expect(url.path == tool.path)
        #expect(await runner.calls.isEmpty)
    }
}
