import Foundation
import Testing
@testable import ProjectManager

@MainActor
struct DefaultRunnerServiceTests {
    private let root = FileManager.default.temporaryDirectory
        .appending(path: "pm-runner-\(UUID().uuidString)")

    private func repository(isPrivate: Bool = true) -> Repository {
        Repository(
            id: "o/r",
            owner: "o",
            name: "r",
            isPrivate: isPrivate,
            defaultBranch: "main"
        )
    }

    private func makeService(
        process: MockProcessRunner = MockProcessRunner(),
        downloader: MockRunnerDownloader = MockRunnerDownloader(),
        client: MockActionsHTTPClient = MockActionsHTTPClient()
    ) -> DefaultRunnerService {
        DefaultRunnerService(
            paths: AppPaths(root: root),
            processRunner: process,
            downloader: downloader,
            http: ActionsHTTP(
                tokenProvider: MockTokenProvider(),
                client: client
            ),
            hostName: "host.local",
            backoff: RestartBackoff(base: .milliseconds(1))
        )
    }

    private func installFakeRunner() throws {
        let directory = AppPaths(root: root).runner(for: "o/r")
        try FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: true
        )
        try "".write(
            to: directory.appending(path: "run.sh"),
            atomically: true,
            encoding: .utf8
        )
    }

    @Test func publicRepositoryIsRefused() async {
        let downloader = MockRunnerDownloader()
        let service = makeService(downloader: downloader)
        await #expect(throws: RunnerError.publicRepository) {
            try await service.install(for: repository(isPrivate: false))
        }
        #expect(await downloader.downloads.isEmpty)
    }

    @Test func installDownloadsExtractsAndRegisters() async throws {
        let process = MockProcessRunner()
        let downloader = MockRunnerDownloader()
        let client = MockActionsHTTPClient()
        await client.setResponse(
            "{\"token\": \"abc\"}",
            for: "POST /repos/o/r/actions/runners/registration-token"
        )
        let service = makeService(
            process: process,
            downloader: downloader,
            client: client
        )
        try await service.install(for: repository())

        let url = try #require(await downloader.downloads.first)
        #expect(
            url.absoluteString == "https://github.com/actions/runner/releases/"
                + "download/v2.339.0/actions-runner-osx-arm64-2.339.0.tar.gz"
        )
        let calls = await process.calls
        #expect(calls.contains { $0.hasPrefix("tar -xzf") })
        #expect(
            calls.contains(
                "config.sh --unattended --url https://github.com/o/r "
                    + "--token abc --name host-pm "
                    + "--labels self-hosted,macOS,pm --replace"
            )
        )
        #expect(await service.state(for: repository()) == .offline)
    }

    private func otherRepository() -> Repository {
        Repository(
            id: "o/other",
            owner: "o",
            name: "other",
            isPrivate: true,
            defaultBranch: "main"
        )
    }

    private func tokenClient() async -> MockActionsHTTPClient {
        let client = MockActionsHTTPClient()
        for id in ["o/r", "o/other"] {
            await client.setResponse(
                "{\"token\": \"abc\"}",
                for: "POST /repos/\(id)/actions/runners/registration-token"
            )
        }
        return client
    }

    @Test func archiveIsDownloadedOnceAndReused() async throws {
        let downloader = MockRunnerDownloader()
        let service = makeService(
            downloader: downloader,
            client: await tokenClient()
        )
        try await service.install(for: repository())
        try await service.install(for: otherRepository())

        #expect(await downloader.downloads.count == 1)
        let archive = AppPaths(root: root).cache.appending(
            path: "actions-runner-osx-arm64-2.339.0.tar.gz"
        )
        #expect(FileManager.default.fileExists(atPath: archive.path))
    }

    @Test func ensureRunningInstallsThenTriesToStart() async {
        let downloader = MockRunnerDownloader()
        let process = MockProcessRunner()
        let service = makeService(
            process: process,
            downloader: downloader,
            client: await tokenClient()
        )
        // The mock `tar` extracts nothing, so the start that follows the
        // install reports the missing runner.
        await #expect(
            throws: RunnerError.launchFailed("The runner is not installed.")
        ) {
            try await service.ensureRunning(for: repository())
        }
        #expect(await downloader.downloads.count == 1)
        let calls = await process.calls
        #expect(calls.contains { $0.hasPrefix("tar -xzf") })
        #expect(calls.contains { $0.hasPrefix("config.sh") })
    }

    @Test func ensureRunningStartsAnInstalledRunnerOnce() async throws {
        try installFakeRunner()
        let downloader = MockRunnerDownloader()
        let service = makeService(
            process: MockProcessRunner(streamLines: ["Listening for Jobs"]),
            downloader: downloader,
            client: await tokenClient()
        )
        try await service.ensureRunning(for: repository())
        try await service.ensureRunning(for: repository())
        #expect(await downloader.downloads.isEmpty)
        #expect(await service.state(for: repository()) != .notInstalled)
        await service.stop(for: repository())
    }

    @Test func ensureRunningRefusesPublicRepositories() async {
        let downloader = MockRunnerDownloader()
        let service = makeService(downloader: downloader)
        await #expect(throws: RunnerError.publicRepository) {
            try await service.ensureRunning(for: repository(isPrivate: false))
        }
        #expect(await downloader.downloads.isEmpty)
    }

    @Test func downloadFailureIsReported() async {
        let service = makeService(
            downloader: MockRunnerDownloader(error: .downloadFailed("x"))
        )
        await #expect(throws: RunnerError.downloadFailed("x")) {
            try await service.install(for: repository())
        }
    }

    @Test func notInstalledUntilRunScriptExists() async throws {
        let service = makeService()
        #expect(await service.state(for: repository()) == .notInstalled)
        try installFakeRunner()
        #expect(await service.state(for: repository()) == .offline)
        await #expect(throws: RunnerError.self) {
            try await makeService().start(for: Repository(
                id: "o/other",
                owner: "o",
                name: "other",
                isPrivate: true,
                defaultBranch: "main"
            ))
        }
    }

    @Test func crashingRunnerEndsFailedAfterTheLimit() async throws {
        try installFakeRunner()
        let service = makeService(
            process: MockProcessRunner(streamLines: ["Listening for Jobs"])
        )
        try await service.start(for: repository())
        var state = RunnerState.offline
        for _ in 0..<300 {
            state = await service.state(for: repository())
            if case .failed = state { break }
            do {
                try await Task.sleep(for: .milliseconds(10))
            } catch {
                break
            }
        }
        guard case .failed = state else {
            Testing.Issue.record("Expected failed, got \(state)")
            return
        }
    }

    @Test func stopLeavesTheRunnerOffline() async throws {
        try installFakeRunner()
        let service = makeService()
        try await service.start(for: repository())
        await service.stop(for: repository())
        #expect(await service.state(for: repository()) == .offline)
    }
}

struct RunnerOutputParserTests {
    @Test func linesMapToStates() {
        #expect(
            RunnerOutputParser.state(
                for: "2026-12-16 09:43:04Z: Listening for Jobs"
            ) == .idle
        )
        #expect(
            RunnerOutputParser.state(
                for: "2026-12-16 09:43:09Z: Running job: Build"
            ) == .busy(job: "Build")
        )
        #expect(
            RunnerOutputParser.state(
                for: "2026-12-16 09:50:00Z: Job Build completed with result: "
                    + "Succeeded"
            ) == .idle
        )
        #expect(RunnerOutputParser.state(for: "Connected to GitHub") == nil)
    }
}

struct RestartBackoffTests {
    private let start = Date(timeIntervalSince1970: 1_000_000)

    @Test func delaysDoubleThenGiveUp() {
        var backoff = RestartBackoff(base: .seconds(2))
        #expect(backoff.recordCrash(at: start) == .seconds(2))
        #expect(
            backoff.recordCrash(at: start.addingTimeInterval(10)) == .seconds(4)
        )
        #expect(
            backoff.recordCrash(at: start.addingTimeInterval(20)) == .seconds(8)
        )
        #expect(backoff.recordCrash(at: start.addingTimeInterval(30)) == nil)
    }

    @Test func oldCrashesFallOutOfTheWindow() {
        var backoff = RestartBackoff(base: .seconds(2))
        _ = backoff.recordCrash(at: start)
        _ = backoff.recordCrash(at: start.addingTimeInterval(1))
        _ = backoff.recordCrash(at: start.addingTimeInterval(2))
        #expect(
            backoff.recordCrash(at: start.addingTimeInterval(700))
                == .seconds(2)
        )
    }
}
