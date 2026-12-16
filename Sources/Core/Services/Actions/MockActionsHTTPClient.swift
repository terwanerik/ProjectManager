import Foundation

public actor MockActionsHTTPClient: ActionsHTTPClient {
    /// Keyed by `"<METHOD> <path>?<query>"`, e.g.
    /// `"GET /repos/a/b/actions/runs?per_page=30"`.
    public var responses: [String: (data: Data, status: Int)]
    public var defaultStatus: Int
    public var error: ActionsError?
    public private(set) var requests: [URLRequest] = []

    public init(
        responses: [String: (data: Data, status: Int)] = [:],
        defaultStatus: Int = 404
    ) {
        self.responses = responses
        self.defaultStatus = defaultStatus
    }

    public func setResponse(
        _ text: String,
        status: Int = 200,
        for key: String
    ) {
        responses[key] = (Data(text.utf8), status)
    }

    public func setError(_ error: ActionsError?) { self.error = error }

    public nonisolated static func key(for request: URLRequest) -> String {
        var key = "\(request.httpMethod ?? "GET") "
        key += request.url?.path(percentEncoded: false) ?? ""
        if let query = request.url?.query { key += "?\(query)" }
        return key
    }

    public func send(
        _ request: URLRequest
    ) async throws(ActionsError) -> (Data, Int) {
        requests.append(request)
        if let error { throw error }
        let response = responses[Self.key(for: request)]
        return (response?.data ?? Data(), response?.status ?? defaultStatus)
    }
}
