import Foundation

/// A small GitHub REST helper: token, headers and status mapping.
nonisolated public struct ActionsHTTP: Sendable {
    private let tokenProvider: any TokenProvider
    private let client: any ActionsHTTPClient

    public init(
        tokenProvider: any TokenProvider,
        client: any ActionsHTTPClient = URLSessionActionsHTTPClient()
    ) {
        self.tokenProvider = tokenProvider
        self.client = client
    }

    /// `path` starts with `/` and may carry a query.
    public func data(
        _ method: String = "GET",
        _ path: String,
        body: Data? = nil
    ) async throws(ActionsError) -> Data {
        let token: String
        do throws(GitHubError) {
            token = try await tokenProvider.token()
        } catch {
            throw error == .notSignedIn
                ? ActionsError.notSignedIn
                : ActionsError.http(0)
        }
        guard let url = URL(string: "https://api.github.com" + path) else {
            throw .notFound
        }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.httpBody = body
        request.setValue(
            "Bearer \(token)",
            forHTTPHeaderField: "Authorization"
        )
        request.setValue(
            "application/vnd.github+json",
            forHTTPHeaderField: "Accept"
        )
        request.setValue(
            "2022-11-28",
            forHTTPHeaderField: "X-GitHub-Api-Version"
        )
        let (data, status) = try await client.send(request)
        switch status {
        case 200..<300: return data
        case 401: throw .notSignedIn
        case 404: throw .notFound
        default: throw .http(status)
        }
    }

    public func decode<T: Decodable>(
        _ type: T.Type,
        _ path: String
    ) async throws(ActionsError) -> T {
        let data = try await data("GET", path)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        do {
            return try decoder.decode(type, from: data)
        } catch {
            throw .decoding(error.localizedDescription)
        }
    }
}
