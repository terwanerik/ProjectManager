import Foundation

public actor MockCoordinatorService: CoordinatorService {
    public var available: Bool
    public var messages: [String: [CoordinatorMessage]]
    public var error: CoordinatorError?
    public private(set) var calls: [String] = []
    public private(set) var openedClones: [URL] = []
    public var terminalURL = URL(filePath: "/tmp/coordinator.command")

    public init(
        available: Bool = true,
        messages: [String: [CoordinatorMessage]] = [:]
    ) {
        self.available = available
        self.messages = messages
    }

    public func setAvailable(_ value: Bool) { available = value }
    public func setMessages(
        _ value: [CoordinatorMessage],
        for repositoryID: String
    ) {
        messages[repositoryID] = value
    }
    public func setError(_ error: CoordinatorError?) { self.error = error }

    public func isAvailable() async -> Bool {
        calls.append("isAvailable")
        return available
    }

    public func open(
        for repository: Repository,
        clone: URL
    ) async throws(CoordinatorError) {
        calls.append("open \(repository.id)")
        openedClones.append(clone)
        if let error { throw error }
    }

    public func setTerminalURL(_ url: URL) { terminalURL = url }

    public func openInTerminal(
        for repository: Repository,
        clone: URL
    ) async throws(CoordinatorError) -> URL {
        calls.append("openInTerminal \(repository.id)")
        openedClones.append(clone)
        if let error { throw error }
        return terminalURL
    }

    public func send(
        _ text: String,
        to repository: Repository
    ) async throws(CoordinatorError) {
        calls.append("send \(repository.id) \(text)")
        if let error { throw error }
        let count = messages[repository.id]?.count ?? 0
        messages[repository.id, default: []].append(
            CoordinatorMessage(
                id: "mock-\(count)",
                author: .you,
                text: text,
                date: Date()
            )
        )
    }

    public func transcript(
        for repository: Repository
    ) async -> AsyncStream<[CoordinatorMessage]> {
        calls.append("transcript \(repository.id)")
        let current = messages[repository.id] ?? []
        return AsyncStream { continuation in
            continuation.yield(current)
            continuation.finish()
        }
    }
}
