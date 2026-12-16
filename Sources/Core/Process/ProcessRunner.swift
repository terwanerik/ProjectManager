import Foundation

nonisolated public struct ProcessStream: Sendable {
    public let events: AsyncStream<ProcessEvent>
    public let terminate: @Sendable () -> Void

    public init(
        events: AsyncStream<ProcessEvent>,
        terminate: @escaping @Sendable () -> Void
    ) {
        self.events = events
        self.terminate = terminate
    }
}

nonisolated public protocol ProcessRunner: Sendable {
    func run(
        _ executable: URL,
        arguments: [String],
        directory: URL?,
        environment: [String: String]?,
        stdin: String?
    ) async throws(ProcessError) -> ProcessOutput

    func stream(
        _ executable: URL,
        arguments: [String],
        directory: URL?,
        environment: [String: String]?
    ) -> ProcessStream
}
