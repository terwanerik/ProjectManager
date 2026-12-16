import Foundation
import Testing
@testable import ProjectManager

@MainActor
struct DefaultProcessRunnerTests {
    private let runner = DefaultProcessRunner()

    @Test func runCapturesStdout() async throws {
        let output = try await runner.run(
            URL(filePath: "/bin/echo"),
            arguments: ["hello"],
            directory: nil,
            environment: nil,
            stdin: nil
        )
        #expect(output.stdout == "hello\n")
        #expect(output.status == 0)
    }

    @Test func runReportsNonZeroStatus() async throws {
        let output = try await runner.run(
            URL(filePath: "/usr/bin/false"),
            arguments: [],
            directory: nil,
            environment: nil,
            stdin: nil
        )
        #expect(output.status == 1)
    }

    @Test func runThrowsWhenExecutableMissing() async {
        await #expect(throws: ProcessError.self) {
            try await runner.run(
                URL(filePath: "/no/such/tool"),
                arguments: [],
                directory: nil,
                environment: nil,
                stdin: nil
            )
        }
    }

    @Test func streamYieldsLinesThenExit() async {
        let stream = runner.stream(
            URL(filePath: "/bin/echo"),
            arguments: ["hello"],
            directory: nil,
            environment: nil
        )
        var events: [ProcessEvent] = []
        for await event in stream.events { events.append(event) }
        #expect(events == [.line("hello"), .exit(0)])
    }
}
