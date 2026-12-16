import Foundation
import OSLog
import Synchronization

nonisolated public struct DefaultProcessRunner: ProcessRunner {
    private let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "App",
        category: "DefaultProcessRunner"
    )

    public init() {}

    /// `environment` is merged over the current environment.
    @concurrent
    public func run(
        _ executable: URL,
        arguments: [String],
        directory: URL?,
        environment: [String: String]?,
        stdin: String?
    ) async throws(ProcessError) -> ProcessOutput {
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

        let collected = Mutex((out: Data(), err: Data()))
        outPipe.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            collected.withLock { $0.out.append(data) }
        }
        errPipe.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            collected.withLock { $0.err.append(data) }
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
        outPipe.fileHandleForReading.readabilityHandler = nil
        errPipe.fileHandleForReading.readabilityHandler = nil
        if let launchError { throw .launchFailed(launchError) }

        let rest = (
            out: outPipe.fileHandleForReading.readDataToEndOfFile(),
            err: errPipe.fileHandleForReading.readDataToEndOfFile()
        )
        let data = collected.withLock { $0 }
        return ProcessOutput(
            status: status ?? -1,
            stdout: String(decoding: data.out + rest.out, as: UTF8.self),
            stderr: String(decoding: data.err + rest.err, as: UTF8.self)
        )
    }

    public func stream(
        _ executable: URL,
        arguments: [String],
        directory: URL?,
        environment: [String: String]?
    ) -> ProcessStream {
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
        outPipe.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            guard !data.isEmpty else {
                handle.readabilityHandler = nil
                return
            }
            for line in outLines.append(data) {
                continuation.yield(.line(line))
            }
        }
        errPipe.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            guard !data.isEmpty else {
                handle.readabilityHandler = nil
                return
            }
            for line in errLines.append(data) {
                continuation.yield(.errorLine(line))
            }
        }
        process.terminationHandler = { finished in
            outPipe.fileHandleForReading.readabilityHandler = nil
            errPipe.fileHandleForReading.readabilityHandler = nil
            let outRest = outPipe.fileHandleForReading.readDataToEndOfFile()
            let errRest = errPipe.fileHandleForReading.readDataToEndOfFile()
            for line in outLines.append(outRest) + outLines.flush() {
                continuation.yield(.line(line))
            }
            for line in errLines.append(errRest) + errLines.flush() {
                continuation.yield(.errorLine(line))
            }
            continuation.yield(.exit(finished.terminationStatus))
            continuation.finish()
        }
        do {
            try process.run()
        } catch {
            logger.error("Launch failed: \(error.localizedDescription)")
            continuation.yield(.errorLine(error.localizedDescription))
            continuation.yield(.exit(-1))
            continuation.finish()
        }
        return ProcessStream(
            events: events,
            terminate: { if process.isRunning { process.terminate() } }
        )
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
