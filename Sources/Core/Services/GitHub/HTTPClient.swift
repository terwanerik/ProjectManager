import Foundation

nonisolated public protocol HTTPClient: Sendable {
    func send(
        _ request: URLRequest
    ) async throws(GitHubError) -> (Data, HTTPURLResponse)
}

nonisolated public struct DefaultHTTPClient: HTTPClient {
    private let session: URLSession

    public init(session: URLSession = DefaultHTTPClient.makeSession()) {
        self.session = session
    }

    /// An ephemeral session without a cache, so polls always hit GitHub.
    public static func makeSession() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: configuration)
    }

    public func send(
        _ request: URLRequest
    ) async throws(GitHubError) -> (Data, HTTPURLResponse) {
        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                throw GitHubError.http(0)
            }
            return (data, http)
        } catch let error as GitHubError {
            throw error
        } catch let error as URLError {
            throw Self.map(error)
        } catch {
            throw .decoding(error.localizedDescription)
        }
    }

    public static func map(_ error: URLError) -> GitHubError {
        switch error.code {
        case .notConnectedToInternet, .networkConnectionLost, .timedOut,
            .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed,
            .dataNotAllowed, .internationalRoamingOff:
            .offline
        default:
            .http(error.errorCode)
        }
    }
}

/// Answers every request with `handler` and records the requests.
public actor MockHTTPClient: HTTPClient {
    public typealias Handler =
        @Sendable (URLRequest) throws(GitHubError) -> (Data, HTTPURLResponse)

    public var handler: Handler
    public private(set) var requests: [URLRequest] = []

    public init(handler: @escaping Handler) {
        self.handler = handler
    }

    public func setHandler(_ handler: @escaping Handler) {
        self.handler = handler
    }

    public func send(
        _ request: URLRequest
    ) async throws(GitHubError) -> (Data, HTTPURLResponse) {
        requests.append(request)
        return try handler(request)
    }

    public nonisolated static func response(
        _ status: Int = 200,
        body: String = "{}",
        headers: [String: String] = [:],
        url: URL = URL(string: "https://api.github.com")!
    ) -> (Data, HTTPURLResponse) {
        // Force unwrap is safe: valid URL and status code.
        let http = HTTPURLResponse(
            url: url,
            statusCode: status,
            httpVersion: nil,
            headerFields: headers
        )!
        return (Data(body.utf8), http)
    }
}
