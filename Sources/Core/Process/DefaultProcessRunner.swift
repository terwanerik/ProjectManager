import Foundation
import OSLog
import Synchronization

nonisolated public struct DefaultProcessRunner: ProcessRunner {
    private let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "App",
        category: "DefaultProcessRunner"
    )

    private let outputGrace: Duration

    public init(outputGrace: Duration = .seconds(2)) {
        self.outputGrace = outputGrace
    }

    /// `environment` is merged over the current environment.
    @concurrent
    public func run(
        _ executable: URL,
        arguments: [String],
        directory: URL?,
        environment: [String: String]?,
        stdin: String?
    ) async throws(ProcessError) -> ProcessOutput {
        let callID = String(UUID().uuidString.prefix(8))
        let summary = Self.summary(
            executable: executable,
            arguments: arguments
        )
        let start = ContinuousClock.now
        let directoryPath = directory?.path(percentEncoded: false) ?? "-"
        logger.debug(
            """
            Run [\(callID, privacy: .public)] \(summary, privacy: .public) \
            in \(directoryPath, privacy: .public)
            """
        )
        let process = makeProcess(
            executable,
            arguments: arguments,
            directory: directory,
            environment: environment
        )
        let outPipe = Pipe()
        let errPipe = Pipe()
        let inPipe = Pipe()
        process.standardOutput = outPipe
        process.standardError = errPipe
        process.standardInput = inPipe

        let out = PipeReader(outPipe.fileHandleForReading)
        let err = PipeReader(errPipe.fileHandleForReading)

        let watchdogLogger = logger
        let watchdog = Task {
            var count = 0
            while true {
                do {
                    try await Task.sleep(for: .seconds(30))
                } catch {
                    return
                }
                count += 1
                watchdogLogger.error(
                    """
                    Still running after \(count * 30)s \
                    [\(callID, privacy: .public)] \
                    \(summary, privacy: .public)
                    """
                )
            }
        }
        var launchError: String?
        let status: Int32? = await withCheckedContinuation {
            (continuation: CheckedContinuation<Int32?, Never>) in
            process.terminationHandler = { finished in
                continuation.resume(returning: finished.terminationStatus)
            }
            do {
                try process.run()
                writeStdin(stdin, to: inPipe)
            } catch {
                launchError = error.localizedDescription
                continuation.resume(returning: nil)
            }
        }
        watchdog.cancel()
        if let launchError {
            outPipe.fileHandleForReading.readabilityHandler = nil
            errPipe.fileHandleForReading.readabilityHandler = nil
            logger.error(
                """
                Launch failed [\(callID, privacy: .public)] \
                \(summary, privacy: .public): \
                \(launchError, privacy: .public)
                """
            )
            throw .launchFailed(launchError)
        }

        let grace = outputGrace
        async let pendingStdout = out.result(waitingAtMost: grace)
        async let pendingStderr = err.result(waitingAtMost: grace)
        let (stdout, stderr) = await (pendingStdout, pendingStderr)
        if stdout.timedOut || stderr.timedOut {
            logger.error(
                """
                Output still open after exit \
                [\(callID, privacy: .public)] \
                \(summary, privacy: .public): kept what arrived
                """
            )
        }
        let output = ProcessOutput(
            status: status ?? -1,
            stdout: String(decoding: stdout.data, as: UTF8.self),
            stderr: String(decoding: stderr.data, as: UTF8.self)
        )
        let ms = Int((ContinuousClock.now - start) / .milliseconds(1))
        let outBytes = stdout.data.count
        let errBytes = stderr.data.count
        logger.debug(
            """
            Done [\(callID, privacy: .public)] \
            status=\(output.status, privacy: .public) \
            in \(ms, privacy: .public)ms \
            out=\(outBytes, privacy: .public)B \
            err=\(errBytes, privacy: .public)B
            """
        )
        if output.status != 0 {
            let errHead = String(output.stderr.prefix(300))
            logger.debug(
                """
                Stderr [\(callID, privacy: .public)]: \
                \(errHead, privacy: .public)
                """
            )
        }
        return output
    }

    public func stream(
        _ executable: URL,
        arguments: [String],
        directory: URL?,
        environment: [String: String]?
    ) -> ProcessStream {
        let callID = String(UUID().uuidString.prefix(8))
        let summary = Self.summary(
            executable: executable,
            arguments: arguments
        )
        logger.debug(
            """
            Stream [\(callID, privacy: .public)] \
            \(summary, privacy: .public)
            """
        )
        let exitLogger = logger
        let process = makeProcess(
            executable,
            arguments: arguments,
            directory: directory,
            environment: environment
        )
        let outPipe = Pipe()
        let errPipe = Pipe()
        process.standardOutput = outPipe
        process.standardError = errPipe

        let (events, continuation) = AsyncStream.makeStream(
            of: ProcessEvent.self
        )
        let outLines = LineBuffer()
        let errLines = LineBuffer()
        let outReader = PipeReader(outPipe.fileHandleForReading) { data in
            for line in outLines.append(data) {
                continuation.yield(.line(line))
            }
        }
        let errReader = PipeReader(errPipe.fileHandleForReading) { data in
            for line in errLines.append(data) {
                continuation.yield(.errorLine(line))
            }
        }
        let grace = outputGrace
        process.terminationHandler = { finished in
            Task {
                async let pendingStdout = outReader.result(
                    waitingAtMost: grace
                )
                async let pendingStderr = errReader.result(
                    waitingAtMost: grace
                )
                let (stdout, stderr) = await (pendingStdout, pendingStderr)
                if stdout.timedOut || stderr.timedOut {
                    exitLogger.error(
                        """
                        Output still open after exit \
                        [\(callID, privacy: .public)] \
                        \(summary, privacy: .public): kept what arrived
                        """
                    )
                }
                for line in outLines.flush() {
                    continuation.yield(.line(line))
                }
                for line in errLines.flush() {
                    continuation.yield(.errorLine(line))
                }
                exitLogger.debug(
                    """
                    Exit [\(callID, privacy: .public)] \
                    status=\(finished.terminationStatus, privacy: .public)
                    """
                )
                continuation.yield(.exit(finished.terminationStatus))
                continuation.finish()
            }
        }
        do {
            try process.run()
        } catch {
            logger.error(
                """
                Launch failed [\(callID, privacy: .public)] \
                \(summary, privacy: .public): \
                \(error.localizedDescription, privacy: .public)
                """
            )
            outPipe.fileHandleForReading.readabilityHandler = nil
            errPipe.fileHandleForReading.readabilityHandler = nil
            continuation.yield(.errorLine(error.localizedDescription))
            continuation.yield(.exit(-1))
            continuation.finish()
        }
        return ProcessStream(
            events: events,
            terminate: { if process.isRunning { process.terminate() } }
        )
    }

    /// The executable name and arguments, shortened for logs.
    public nonisolated static func summary(
        executable: URL,
        arguments: [String]
    ) -> String {
        let shown = arguments.map { argument -> String in
            let flat = argument.replacingOccurrences(of: "\n", with: "⏎")
            guard flat.count > 60 else { return flat }
            return "\(flat.prefix(60))…(\(flat.count) chars)"
        }
        return ([executable.lastPathComponent] + shown)
            .joined(separator: " ")
    }

    private func makeProcess(
        _ executable: URL,
        arguments: [String],
        directory: URL?,
        environment: [String: String]?
    ) -> Process {
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        process.currentDirectoryURL = directory
        if let environment {
            process.environment = ProcessInfo.processInfo.environment
                .merging(environment) { _, new in new }
        }
        return process
    }

    private func writeStdin(_ text: String?, to pipe: Pipe) {
        do {
            if let text {
                try pipe.fileHandleForWriting.write(
                    contentsOf: Data(text.utf8)
                )
            }
            try pipe.fileHandleForWriting.close()
        } catch {
            logger.error("Write stdin failed: \(error.localizedDescription)")
        }
    }
}

nonisolated private final class LineBuffer: Sendable {
    private let storage = Mutex(Data())

    func append(_ data: Data) -> [String] {
        storage.withLock { buffer in
            buffer.append(data)
            var lines: [String] = []
            while let index = buffer.firstIndex(of: 0x0A) {
                lines.append(
                    String(
                        decoding: buffer[buffer.startIndex..<index],
                        as: UTF8.self
                    )
                )
                buffer.removeSubrange(buffer.startIndex...index)
            }
            return lines
        }
    }

    func flush() -> [String] {
        storage.withLock { buffer in
            defer { buffer.removeAll() }
            return buffer.isEmpty
                ? [] : [String(decoding: buffer, as: UTF8.self)]
        }
    }
}
