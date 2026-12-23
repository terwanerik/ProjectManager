import Foundation
import Synchronization
import Testing
@testable import ProjectManager

struct DefaultUsageServiceTests {
    private let key = "claude -p /usage --output-format stream-json "
        + "--verbose --setting-sources project,local"

    private let text = """
        Current session: 23% used · 58m of 5h · \
        resets Dec 23 at 3:40pm (Europe/Amsterdam)
        Current week (all models): 13% used · day 5 of 7 · \
        resets Dec 25 at 1pm (Europe/Amsterdam)
        """

    private func resultLine() throws -> String {
        let object: [String: Any] = [
            "type": "result",
            "subtype": "success",
            "result": text
        ]
        let data = try JSONSerialization.data(withJSONObject: object)
        return String(decoding: data, as: UTF8.self)
    }

    @Test
    func runsClaudeAndParsesUsage() async throws {
        let runner = MockProcessRunner(
            outputs: [
                key: ProcessOutput(
                    status: 0,
                    stdout: try resultLine(),
                    stderr: ""
                )
            ]
        )
        let service = DefaultUsageService(
            runner: runner,
            locator: MockExecutableLocator(),
            home: "/Users/test"
        )

        let usage = try await service.fetch()

        #expect(usage.session.percent == 23)
        #expect(usage.week?.percent == 13)
        #expect(await runner.calls == [key])
        let environments = await runner.runEnvironments
        let path = environments.first??["PATH"] ?? ""
        #expect(path.contains("/Users/test/.local/bin"))
        #expect(path.contains("/opt/homebrew/bin"))
    }

    @Test
    func locatorFailureMapsToProcessError() async {
        let service = DefaultUsageService(
            runner: MockProcessRunner(),
            locator: MockExecutableLocator(error: .notFound("claude"))
        )

        await #expect(
            throws: UsageError.process(
                ProcessError.notFound("claude").localizedDescription
            )
        ) {
            try await service.fetch()
        }
    }

    @Test
    func nonZeroExitWithUnparsableOutputReportsStderr() async {
        let runner = MockProcessRunner(
            outputs: [
                key: ProcessOutput(status: 1, stdout: "", stderr: "boom")
            ]
        )
        let service = DefaultUsageService(
            runner: runner,
            locator: MockExecutableLocator()
        )

        await #expect(throws: UsageError.process("boom")) {
            try await service.fetch()
        }
    }

    @Test
    func nonZeroExitWithParsableOutputStillSucceeds() async throws {
        let runner = MockProcessRunner(
            outputs: [
                key: ProcessOutput(status: 1, stdout: text, stderr: "x")
            ]
        )
        let service = DefaultUsageService(
            runner: runner,
            locator: MockExecutableLocator()
        )

        let usage = try await service.fetch()

        #expect(usage.session.percent == 23)
    }

    @Test
    func runnerFailureMapsToProcessError() async {
        let runner = MockProcessRunner()
        await runner.setError(.launchFailed("nope"))
        let service = DefaultUsageService(
            runner: runner,
            locator: MockExecutableLocator()
        )

        await #expect(
            throws: UsageError.process(
                ProcessError.launchFailed("nope").localizedDescription
            )
        ) {
            try await service.fetch()
        }
    }

    @Test
    func fetchDoesNotRunOnMainThread() async throws {
        let runner = ThreadRecordingRunner(stdout: text)
        let service = DefaultUsageService(
            runner: runner,
            locator: MockExecutableLocator()
        )

        _ = try await service.fetch()

        #expect(runner.mainThreadFlags.withLock { $0 } == [false])
    }
}

/// A synchronous hop: `Thread.isMainThread` is unavailable in async code.
nonisolated private func onMainThread() -> Bool { Thread.isMainThread }

nonisolated private final class ThreadRecordingRunner: ProcessRunner {
    let stdout: String
    let mainThreadFlags = Mutex<[Bool]>([])

    init(stdout: String) {
        self.stdout = stdout
    }

    func run(
        _ executable: URL,
        arguments: [String],
        directory: URL?,
        environment: [String: String]?,
        stdin: String?
    ) async throws(ProcessError) -> ProcessOutput {
        let isMain = onMainThread()
        mainThreadFlags.withLock { $0.append(isMain) }
        return ProcessOutput(status: 0, stdout: stdout, stderr: "")
    }

    func stream(
        _ executable: URL,
        arguments: [String],
        directory: URL?,
        environment: [String: String]?
    ) -> ProcessStream {
        ProcessStream(events: AsyncStream { $0.finish() }, terminate: {})
    }
}
