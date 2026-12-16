import Foundation

nonisolated public protocol ExecutableLocator: Sendable {
    func locate(_ name: String) async throws(ProcessError) -> URL
}
