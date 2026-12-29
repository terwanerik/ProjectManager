import Foundation

public actor MockLogStore: LogStore {
    public var logs: [UUID: [LogEntry]]
    public var lastAssistantTexts: [UUID: String] = [:]
    public private(set) var calls: [String] = []

    public init(logs: [UUID: [LogEntry]] = [:]) {
        self.logs = logs
    }

    public func setLog(_ entries: [LogEntry], for sessionID: UUID) {
        logs[sessionID] = entries
    }

    public func entries(sessionID: UUID, worktree: URL) async -> [LogEntry] {
        calls.append("entries \(sessionID)")
        return logs[sessionID] ?? []
    }

    public func lastAssistantText(
        sessionID: UUID,
        worktree: URL
    ) async -> String? {
        calls.append("lastAssistantText \(sessionID)")
        return lastAssistantTexts[sessionID]
    }

    public func setLastAssistantText(_ text: String, for sessionID: UUID) {
        lastAssistantTexts[sessionID] = text
    }

    public func follow(
        sessionID: UUID,
        worktree: URL
    ) async -> AsyncStream<[LogEntry]> {
        calls.append("follow \(sessionID)")
        let current = logs[sessionID] ?? []
        return AsyncStream { continuation in
            continuation.yield(current)
            continuation.finish()
        }
    }
}
