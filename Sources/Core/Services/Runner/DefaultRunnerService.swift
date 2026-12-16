import Foundation
import OSLog

public actor DefaultRunnerService: RunnerService {
    /// Pinned runner release.
    public nonisolated static let runnerVersion = "2.339.0"

    private let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "App",
        category: "RunnerService"
    )
    private let paths: AppPaths
    private let processRunner: any ProcessRunner
    private let downloader: any RunnerDownloader
    private let http: ActionsHTTP
    private let hostName: String
    private let backoff: RestartBackoff
    private let now: @Sendable () -> Date

    private var states: [String: RunnerState] = [:]
    private var supervisors: [String: Task<Void, Never>] = [:]
    private var streams: [String: ProcessStream] = [:]
    private var archiveDownload: Task<RunnerError?, Never>?

    public init(
        paths: AppPaths,
        processRunner: any ProcessRunner,
        downloader: any RunnerDownloader = URLSessionRunnerDownloader(),
        http: ActionsHTTP,
        hostName: String = ProcessInfo.processInfo.hostName,
        backoff: RestartBackoff = RestartBackoff(),
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.paths = paths
        self.processRunner = processRunner
        self.downloader = downloader
        self.http = http
        self.hostName = hostName.replacingOccurrences(of: ".local", with: "")
        self.backoff = backoff
        self.now = now
    }

    // MARK: RunnerService

    public func state(for repository: Repository) async -> RunnerState {
        if let state = states[repository.id] { return state }
        return isInstalled(repository) ? .offline : .notInstalled
    }

    public func install(for repository: Repository) async throws(RunnerError) {
        guard repository.isPrivate else { throw .publicRepository }
        let directory = paths.runner(for: repository.id)
        do {
            try FileManager.default.createDirectory(
                at: directory,
                withIntermediateDirectories: true
            )
        } catch {
            throw .downloadFailed(error.localizedDescription)
        }
        if !isInstalled(repository) {
            try await downloadAndExtract(into: directory)
        }
        if !FileManager.default.fileExists(
            atPath: directory.appending(path: ".runner").path
        ) {
            try await register(repository, in: directory)
        }
        logger.info("Runner installed")
        states[repository.id] = .offline
    }

    public func start(for repository: Repository) async throws(RunnerError) {
        guard repository.isPrivate else { throw .publicRepository }
        guard isInstalled(repository) else {
            throw .launchFailed("The runner is not installed.")
        }
        guard supervisors[repository.id] == nil else { return }
        states[repository.id] = .offline
        supervisors[repository.id] = Task { [weak self] in
            await self?.supervise(repository)
        }
    }

    public func ensureRunning(
        for repository: Repository
    ) async throws(RunnerError) {
        guard repository.isPrivate else { throw .publicRepository }
        guard supervisors[repository.id] == nil else { return }
        try await install(for: repository)
        try await start(for: repository)
    }

    public func stop(for repository: Repository) async {
        supervisors[repository.id]?.cancel()
        supervisors[repository.id] = nil
        streams[repository.id]?.terminate()
        streams[repository.id] = nil
        states[repository.id] = isInstalled(repository)
            ? .offline
            : .notInstalled
    }

    public func restart(for repository: Repository) async throws(RunnerError) {
        await stop(for: repository)
        try await start(for: repository)
    }

    // MARK: Install

    private func isInstalled(_ repository: Repository) -> Bool {
        FileManager.default.fileExists(
            atPath: paths.runner(for: repository.id)
                .appending(path: "run.sh").path
        )
    }

    private func downloadAndExtract(
        into directory: URL
    ) async throws(RunnerError) {
        let version = Self.runnerVersion
        let file = "actions-runner-osx-arm64-\(version).tar.gz"
        guard let url = URL(
            string: "https://github.com/actions/runner/releases/download/"
                + "v\(version)/\(file)"
        ) else {
            throw .downloadFailed("Bad URL")
        }
        let archive = try await cachedArchive(file: file, url: url)
        do {
            let output = try await processRunner.run(
                URL(filePath: "/usr/bin/tar"),
                arguments: ["-xzf", archive.path, "-C", directory.path],
                directory: nil,
                environment: nil,
                stdin: nil
            )
            guard output.status == 0 else {
                throw RunnerError.downloadFailed(output.stderr)
            }
        } catch let error as RunnerError {
            throw error
        } catch {
            throw .downloadFailed(error.localizedDescription)
        }
    }

    /// Downloads the archive once; concurrent installs share the download.
    private func cachedArchive(
        file: String,
        url: URL
    ) async throws(RunnerError) -> URL {
        let archive = paths.cache.appending(path: file)
        if FileManager.default.fileExists(atPath: archive.path) {
            return archive
        }
        if archiveDownload == nil {
            let downloader = downloader
            archiveDownload = Task { () async -> RunnerError? in
                do {
                    try FileManager.default.createDirectory(
                        at: archive.deletingLastPathComponent(),
                        withIntermediateDirectories: true
                    )
                    try await downloader.download(url, to: archive)
                    return nil
                } catch let error as RunnerError {
                    return error
                } catch {
                    return .downloadFailed(error.localizedDescription)
                }
            }
        }
        guard let download = archiveDownload else { return archive }
        defer { archiveDownload = nil }
        if let error = await download.value { throw error }
        return archive
    }

    private func register(
        _ repository: Repository,
        in directory: URL
    ) async throws(RunnerError) {
        let token: String
        do {
            let data = try await http.data(
                "POST",
                "/repos/\(repository.id)/actions/runners/registration-token"
            )
            token = try JSONDecoder().decode(
                RegistrationToken.self,
                from: data
            ).token
        } catch {
            throw .registrationFailed(error.localizedDescription)
        }
        do {
            let output = try await processRunner.run(
                directory.appending(path: "config.sh"),
                arguments: [
                    "--unattended",
                    "--url", "https://github.com/\(repository.id)",
                    "--token", token,
                    "--name", "\(hostName)-pm",
                    "--labels", "self-hosted,macOS,pm",
                    "--replace"
                ],
                directory: directory,
                environment: nil,
                stdin: nil
            )
            guard output.status == 0 else {
                throw RunnerError.registrationFailed(output.stderr)
            }
        } catch let error as RunnerError {
            throw error
        } catch {
            throw .registrationFailed(error.localizedDescription)
        }
    }

    // MARK: Supervision

    /// Runs `run.sh`; restarts it after a crash with backoff until the
    /// limit is hit, then marks the runner failed.
    private func supervise(_ repository: Repository) async {
        let id = repository.id
        let directory = paths.runner(for: id)
        var policy = backoff
        while !Task.isCancelled {
            let stream = processRunner.stream(
                directory.appending(path: "run.sh"),
                arguments: [],
                directory: directory,
                environment: nil
            )
            streams[id] = stream
            for await event in stream.events {
                guard !Task.isCancelled else { break }
                switch event {
                case .line(let line), .errorLine(let line):
                    if let state = RunnerOutputParser.state(for: line) {
                        states[id] = state
                    }
                case .exit(let status):
                    logger.error("Runner exited with \(status)")
                }
            }
            guard !Task.isCancelled else { return }
            guard let delay = policy.recordCrash(at: now()) else {
                states[id] = .failed(
                    message: "The runner stopped too many times."
                )
                supervisors[id] = nil
                streams[id] = nil
                return
            }
            states[id] = .offline
            do {
                try await Task.sleep(for: delay)
            } catch {
                return
            }
        }
    }

    nonisolated private struct RegistrationToken: Decodable {
        let token: String
    }
}
