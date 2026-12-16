import Foundation

/// The one seam to the network, so tests never touch it.
nonisolated public protocol ActionsHTTPClient: Sendable {
    func send(
        _ request: URLRequest
    ) async throws(ActionsError) -> (Data, Int)
}

nonisolated public struct URLSessionActionsHTTPClient: ActionsHTTPClient {
    public init() {}

    @concurrent
    public func send(
        _ request: URLRequest
    ) async throws(ActionsError) -> (Data, Int) {
        do {
            let (data, response) = try await URLSession.shared.data(
                for: request
            )
            guard let http = response as? HTTPURLResponse else {
                throw ActionsError.http(0)
            }
            return (data, http.statusCode)
        } catch let error as ActionsError {
            throw error
        } catch {
            // shortcut: transport errors (offline, timeout) share http(0),
            // ActionsError has no offline case; upgrade when it gets one.
            throw ActionsError.http(0)
        }
    }
}
