import Foundation
import Synchronization

public actor MockProcessRunner: ProcessRunner {
    /// Keyed by `<executable name> <arguments joined by space>`.
    public var outputs: [String: ProcessOutput]
    public var defaultOutput: ProcessOutput
    public var error: ProcessError?
    public private(set) var calls: [String] = []
    /// The environment passed to each `run` call.
    public private(set) var runEnvironments: [[String: String]?] = []
    /// Outputs handed out in order per key; the last one repeats.
    public var sequences: [String: [ProcessOutput]] = [:]

    private nonisolated let streamed =
        Mutex<[[String: String]?]>([])

    /// The environment passed to each `stream` call.
    public nonisolated var streamEnvironments: [[String: String]?] {
        streamed.withLock { $0 }
    }

    private nonisolated let streamLines: [String]

    public init(
        outputs: [String: ProcessOutput] = [:],
        defaultOutput: ProcessOutput = ProcessOutput(
            status: 0,
            stdout: "",
            stderr: ""
        ),
        streamLines: [String] = []
    ) {
        self.outputs = outputs
        self.defaultOutput = defaultOutput
        self.streamLines = streamLines
    }

    public func setOutput(_ output: ProcessOutput, for key: String) {
        outputs[key] = output
    }

    public func setSequence(_ outputs: [ProcessOutput], for key: String) {
        sequences[key] = outputs
    }

    public func setError(_ error: ProcessError?) {
        self.error = error
    }

    public func run(
        _ executable: URL,
        arguments: [String],
        directory: URL?,
        environment: [String: String]?,
        stdin: String?
    ) async throws(ProcessError) -> ProcessOutput {
        let key = ([executable.lastPathComponent] + arguments)
            .joined(separator: " ")
        calls.append(key)
        runEnvironments.append(environment)
        if let error { throw error }
        if var queue = sequences[key], let first = queue.first {
            if queue.count > 1 { queue.removeFirst() }
            sequences[key] = queue
            return first
        }
        return outputs[key] ?? defaultOutput
    }

    public nonisolated func stream(
        _ executable: URL,
        arguments: [String],
        directory: URL?,
        environment: [String: String]?
    ) -> ProcessStream {
        streamed.withLock { $0.append(environment) }
        let lines = streamLines
        let events = AsyncStream<ProcessEvent> { continuation in
            for line in lines { continuation.yield(.line(line)) }
            continuation.yield(.exit(0))
            continuation.finish()
        }
        return ProcessStream(events: events, terminate: {})
    }
}
