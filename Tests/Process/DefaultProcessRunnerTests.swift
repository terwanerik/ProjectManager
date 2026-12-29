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

    @Test func runNeverLosesOutput() async throws {
        let runner = runner
        let outputs = await withTaskGroup(of: String.self) { group in
            for _ in 0..<200 {
                group.addTask {
                    do {
                        return try await runner.run(
                            URL(filePath: "/bin/echo"),
                            arguments: ["hello"],
                            directory: nil,
                            environment: nil,
                            stdin: nil
                        ).stdout
                    } catch {
                        return "error: \(error)"
                    }
                }
            }
            var all: [String] = []
            for await output in group { all.append(output) }
            return all
        }
        #expect(outputs.count == 200)
        #expect(outputs.allSatisfy { $0 == "hello\n" })
    }

    @Test func streamNeverLosesTheLastLine() async {
        for _ in 0..<100 {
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

    @Test func runReturnsWhenAChildKeepsThePipeOpen() async throws {
        let patient = DefaultProcessRunner(outputGrace: .milliseconds(500))
        let clock = ContinuousClock()
        let start = clock.now
        let output = try await patient.run(
            URL(filePath: "/bin/sh"),
            arguments: ["-c", "sleep 30 & echo hi"],
            directory: nil,
            environment: nil,
            stdin: nil
        )
        let elapsed = clock.now - start
        #expect(output.stdout == "hi\n")
        #expect(output.status == 0)
        #expect(elapsed < .seconds(10))
    }

    @Test func streamFinishesWhenAChildKeepsThePipeOpen() async {
        let patient = DefaultProcessRunner(outputGrace: .milliseconds(500))
        let clock = ContinuousClock()
        let start = clock.now
        let stream = patient.stream(
            URL(filePath: "/bin/sh"),
            arguments: ["-c", "sleep 30 & echo hi"],
            directory: nil,
            environment: nil
        )
        var events: [ProcessEvent] = []
        for await event in stream.events {
            events.append(event)
        }
        let elapsed = clock.now - start
        #expect(events == [.line("hi"), .exit(0)])
        #expect(elapsed < .seconds(10))
    }
}
