import Foundation

nonisolated public protocol CoordinatorService: Sendable {
    /// Rex is installed and its server is up.
    func isAvailable() async -> Bool
    func open(
        for repository: Repository,
        clone: URL
    ) async throws(CoordinatorError)
    func send(
        _ text: String,
        to repository: Repository
    ) async throws(CoordinatorError)
    func transcript(
        for repository: Repository
    ) async -> AsyncStream<[CoordinatorMessage]>
}
