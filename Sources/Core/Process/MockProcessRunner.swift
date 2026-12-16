import Foundation

public actor MockProcessRunner: ProcessRunner {
    /// Keyed by `<executable name> <arguments joined by space>`.
    public var outputs: [String: ProcessOutput]
    public var defaultOutput: ProcessOutput
    public var error: ProcessError?
    public private(set) var calls: [String] = []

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
        if let error { throw error }
        return outputs[key] ?? defaultOutput
    }

    public nonisolated func stream(
        _ executable: URL,
        arguments: [String],
        directory: URL?,
        environment: [String: String]?
    ) -> ProcessStream {
        let lines = streamLines
        let events = AsyncStream<ProcessEvent> { continuation in
            for line in lines { continuation.yield(.line(line)) }
            continuation.yield(.exit(0))
            continuation.finish()
        }
        return ProcessStream(events: events, terminate: {})
    }
}
