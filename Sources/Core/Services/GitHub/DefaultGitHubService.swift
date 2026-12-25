import Foundation
import OSLog

public actor DefaultGitHubService: GitHubService {
    private let tokens: any TokenProvider
    private let http: any HTTPClient
    private let rest = URL(string: "https://api.github.com")!
    private let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "App",
        category: "GitHubService"
    )
    private static let maxPages = 50
    /// repository id -> status name -> status id
    private var statusIDs: [String: [String: String]] = [:]

    public init(
        tokens: any TokenProvider,
        http: any HTTPClient = DefaultHTTPClient()
    ) {
        self.tokens = tokens
        self.http = http
    }

    // MARK: Reads

    public func currentUser() async throws(GitHubError) -> String {
        let (data, _) = try await get("/user")
        return try Self.decode(LoginDTO.self, data).login
    }

    public func repositories() async throws(GitHubError) -> [Repository] {
        let (data, _) = try await get("/user/repos?per_page=100&sort=pushed")
        return try Self.decode([RestRepositoryDTO].self, data).map {
            Self.repository($0)
        }
    }

    public func repository(
        _ id: String
    ) async throws(GitHubError) -> Repository {
        let (data, _) = try await get("/repos/\(id)")
        return Self.repository(try Self.decode(RestRepositoryDTO.self, data))
    }

    private static func repository(_ dto: RestRepositoryDTO) -> Repository {
        Repository(
            id: dto.fullName,
            owner: dto.owner.login,
            name: dto.name,
            isPrivate: dto.private,
            defaultBranch: dto.defaultBranch
        )
    }

    public func issues(
        in repository: Repository,
        etag: String?
    ) async throws(GitHubError) -> IssuePage {
        var headers: [String: String] = [:]
        if let etag { headers["If-None-Match"] = etag }
        let (_, probe) = try await send(
            "GET",
            "/repos/\(repository.id)/issues?state=all&per_page=1"
                + "&sort=updated&direction=desc",
            headers: headers,
            allowNotModified: true
        )
        let limit = Self.rateLimit(probe)
        let newTag = probe.value(forHTTPHeaderField: "ETag")
        if probe.statusCode == 304 {
            return IssuePage(issues: nil, etag: etag, rateLimit: limit)
        }
        let result = try await graphQL(
            IssuesQueryDTO.self,
            GitHubQueries.issues,
            ["owner": repository.owner, "name": repository.name]
        )
        let nodes = result.repository.open.nodes
            + result.repository.closed.nodes
        return IssuePage(
            issues: nodes.map { $0.issue(in: repository.id) },
            etag: newTag,
            rateLimit: limit
        )
    }

    public func comments(
        on issue: Int,
        in repository: Repository
    ) async throws(GitHubError) -> [Comment] {
        try await getAll(
            [RestCommentDTO].self,
            "/repos/\(repository.id)/issues/\(issue)/comments?per_page=100"
        ).map { $0.comment(on: issue) }
    }

    public func pullRequests(
        in repository: Repository
    ) async throws(GitHubError) -> [PullRequest] {
        let result = try await graphQL(
            PullRequestsQueryDTO.self,
            GitHubQueries.pullRequests,
            ["owner": repository.owner, "name": repository.name]
        )
        return (result.repository.open.nodes
            + result.repository.closed.nodes)
            .map { $0.pullRequest(in: repository.id) }
    }

    public func collaborators(
        in repository: Repository
    ) async throws(GitHubError) -> [String] {
        let (data, _) = try await get(
            "/repos/\(repository.id)/collaborators?per_page=100"
                + "&permission=push"
        )
        return try Self.decode([LoginDTO].self, data).map(\.login)
    }

    // MARK: Writes

    public func setStatus(
        _ status: IssueStatus,
        of issue: Issue
    ) async throws(GitHubError) {
        let statusID = try await statusID(for: status, in: issue.repositoryID)
        _ = try await graphQL(
            EmptyMutationDTO.self,
            GitHubQueries.setIssueStatus,
            ["issueId": issue.nodeID, "statusId": statusID]
        )
    }

    public func addLabel(
        _ label: String,
        to issue: Int,
        in repository: Repository
    ) async throws(GitHubError) {
        _ = try await send(
            "POST",
            "/repos/\(repository.id)/issues/\(issue)/labels",
            body: ["labels": [label]]
        )
    }

    public func removeLabel(
        _ label: String,
        from issue: Int,
        in repository: Repository
    ) async throws(GitHubError) {
        let name = label.addingPercentEncoding(
            withAllowedCharacters: .urlPathAllowed
        ) ?? label
        do throws(GitHubError) {
            _ = try await send(
                "DELETE",
                "/repos/\(repository.id)/issues/\(issue)/labels/\(name)"
            )
        } catch GitHubError.notFound {
            // Already gone: nothing to remove.
        }
    }

    public func updatePullRequestBase(
        _ number: Int,
        base: String,
        in repository: Repository
    ) async throws(GitHubError) {
        _ = try await send(
            "PATCH",
            "/repos/\(repository.id)/pulls/\(number)",
            body: ["base": base]
        )
    }

    public func closeIssue(
        _ number: Int,
        reason: IssueCloseReason,
        in repository: Repository
    ) async throws(GitHubError) {
        _ = try await send(
            "PATCH",
            "/repos/\(repository.id)/issues/\(number)",
            body: ["state": "closed", "state_reason": reason.gitHubValue]
        )
    }

    public func postComment(
        _ body: String,
        on issue: Int,
        in repository: Repository
    ) async throws(GitHubError) -> Comment {
        let (data, _) = try await send(
            "POST",
            "/repos/\(repository.id)/issues/\(issue)/comments",
            body: ["body": body]
        )
        return try Self.decode(RestCommentDTO.self, data).comment(on: issue)
    }

    public func replyToReviewComment(
        _ body: String,
        commentID: Int,
        pullRequest: Int,
        in repository: Repository
    ) async throws(GitHubError) {
        _ = try await send(
            "POST",
            "/repos/\(repository.id)/pulls/\(pullRequest)/comments/"
                + "\(commentID)/replies",
            body: ["body": body]
        )
    }

    public func createIssue(
        title: String,
        body: String,
        in repository: Repository
    ) async throws(GitHubError) -> Issue {
        let (data, _) = try await send(
            "POST",
            "/repos/\(repository.id)/issues",
            body: ["title": title, "body": body]
        )
        let dto = try Self.decode(RestIssueDTO.self, data)
        return Issue(
            number: dto.number,
            nodeID: dto.nodeId,
            repositoryID: repository.id,
            title: dto.title,
            body: dto.body ?? "",
            author: dto.user?.login ?? "ghost",
            status: .backlog,
            labels: dto.labels.map(\.name),
            assignees: dto.assignees.map(\.login),
            updatedAt: dto.updatedAt
        )
    }

    public func defaultBranch(
        of repository: Repository
    ) async throws(GitHubError) -> BranchHead {
        let (repoData, _) = try await get("/repos/\(repository.id)")
        let name = try Self.decode(RestRepositoryDTO.self, repoData)
            .defaultBranch
        let (refData, _) = try await get(
            "/repos/\(repository.id)/git/ref/heads/\(name)"
        )
        let sha = try Self.decode(GitRefDTO.self, refData).object.sha
        return BranchHead(name: name, sha: sha)
    }

    public func createBranch(
        _ name: String,
        at sha: String,
        in repository: Repository
    ) async throws(GitHubError) {
        do throws(GitHubError) {
            _ = try await send(
                "POST",
                "/repos/\(repository.id)/git/refs",
                body: ["ref": "refs/heads/\(name)", "sha": sha]
            )
        } catch GitHubError.http(422) {
            // Already exists: reuse it.
        }
    }

    public func fileSHA(
        _ path: String,
        branch: String,
        in repository: Repository
    ) async throws(GitHubError) -> String? {
        do throws(GitHubError) {
            let (data, _) = try await get(
                "/repos/\(repository.id)/contents/\(path)?ref=\(branch)"
            )
            return try Self.decode(ShaDTO.self, data).sha
        } catch GitHubError.notFound {
            return nil
        }
    }

    public func putFile(
        _ path: String,
        contents: String,
        message: String,
        branch: String,
        sha: String?,
        in repository: Repository
    ) async throws(GitHubError) {
        var body: [String: any Sendable] = [
            "message": message,
            "content": Data(contents.utf8).base64EncodedString(),
            "branch": branch
        ]
        if let sha { body["sha"] = sha }
        _ = try await send(
            "PUT",
            "/repos/\(repository.id)/contents/\(path)",
            body: body
        )
    }

    public func openPullRequest(
        title: String,
        body: String,
        head: String,
        base: String,
        in repository: Repository
    ) async throws(GitHubError) -> URL {
        do throws(GitHubError) {
            let (data, _) = try await send(
                "POST",
                "/repos/\(repository.id)/pulls",
                body: [
                    "title": title,
                    "body": body,
                    "head": head,
                    "base": base
                ]
            )
            return try Self.decode(HTMLURLDTO.self, data).htmlUrl
        } catch GitHubError.http(422) {
            let (data, _) = try await get(
                "/repos/\(repository.id)/pulls?head=\(repository.owner):"
                    + "\(head)&state=open"
            )
            guard let first = try Self.decode([HTMLURLDTO].self, data).first
            else { throw .http(422) }
            return first.htmlUrl
        }
    }

    // MARK: Statuses

    private func statusID(
        for status: IssueStatus,
        in repositoryID: String
    ) async throws(GitHubError) -> String {
        if let id = statusIDs[repositoryID]?[status.gitHubName] { return id }
        let parts = repositoryID.split(separator: "/").map(String.init)
        guard parts.count == 2 else { throw .notFound }
        let result: StatusesQueryDTO
        do throws(GitHubError) {
            result = try await graphQL(
                StatusesQueryDTO.self,
                GitHubQueries.planningStatuses,
                ["owner": parts[0], "name": parts[1]]
            )
        } catch GitHubError.decoding {
            throw .statusUnavailable
        }
        statusIDs[repositoryID] = Dictionary(
            result.repository.planningStatuses.nodes.map { ($0.name, $0.id) },
            uniquingKeysWith: { first, _ in first }
        )
        guard let id = statusIDs[repositoryID]?[status.gitHubName] else {
            throw .statusUnavailable
        }
        return id
    }

    // MARK: Transport

    private func get(
        _ path: String
    ) async throws(GitHubError) -> (Data, HTTPURLResponse) {
        try await send("GET", path)
    }

    private func getAll<T: Decodable & Sendable>(
        _ type: [T].Type,
        _ path: String
    ) async throws(GitHubError) -> [T] {
        var (data, response) = try await get(path)
        var items = try Self.decode(type, data)
        var pages = 1
        while let next = Self.nextPageURL(from: response) {
            guard pages < Self.maxPages else {
                logger.error("Pagination stopped at \(Self.maxPages) pages")
                break
            }
            (data, response) = try await send("GET", url: next)
            items += try Self.decode(type, data)
            pages += 1
        }
        return items
    }

    /// The `rel="next"` URL of a `Link` header, if there is one.
    nonisolated public static func nextPageURL(
        from response: HTTPURLResponse
    ) -> URL? {
        guard let link = response.value(forHTTPHeaderField: "Link")
        else { return nil }
        for entry in link.split(separator: ",") {
            let parts = entry.split(separator: ";")
            guard let target = parts.first,
                  parts.dropFirst().contains(where: {
                      $0.filter { !$0.isWhitespace } == "rel=\"next\""
                  })
            else { continue }
            let trimmed = target.trimmingCharacters(in: .whitespaces)
            guard trimmed.hasPrefix("<"), trimmed.hasSuffix(">")
            else { continue }
            return URL(string: String(trimmed.dropFirst().dropLast()))
        }
        return nil
    }

    private func graphQL<T: Decodable & Sendable>(
        _ type: T.Type,
        _ query: String,
        _ variables: [String: String]
    ) async throws(GitHubError) -> T {
        let (data, response) = try await send(
            "POST",
            "/graphql",
            body: ["query": query, "variables": variables]
        )
        let envelope = try Self.decode(GraphQLEnvelope<T>.self, data)
        if let failure = envelope.errors?.first {
            if failure.type == "RATE_LIMITED" {
                throw .rateLimited(until: Self.rateLimit(response).reset)
            }
            if envelope.data == nil { throw .decoding(failure.message) }
        }
        guard let value = envelope.data else {
            throw .decoding("Empty GraphQL answer")
        }
        return value
    }

    private func send(
        _ method: String,
        _ path: String,
        headers: [String: String] = [:],
        body: [String: any Sendable]? = nil,
        allowNotModified: Bool = false
    ) async throws(GitHubError) -> (Data, HTTPURLResponse) {
        guard let url = URL(string: rest.absoluteString + path) else {
            throw .notFound
        }
        return try await send(
            method,
            url: url,
            headers: headers,
            body: body,
            allowNotModified: allowNotModified
        )
    }

    private func send(
        _ method: String,
        url: URL,
        headers: [String: String] = [:],
        body: [String: any Sendable]? = nil,
        allowNotModified: Bool = false
    ) async throws(GitHubError) -> (Data, HTTPURLResponse) {
        guard url.scheme == rest.scheme, url.host() == rest.host() else {
            throw .decoding("Unexpected pagination URL")
        }
        let token = try await tokens.token()
        var request = URLRequest(url: url)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.httpMethod = method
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
        for (key, value) in headers {
            request.setValue(value, forHTTPHeaderField: key)
        }
        if let body {
            request.setValue(
                "application/json",
                forHTTPHeaderField: "Content-Type"
            )
            do {
                request.httpBody = try JSONSerialization.data(
                    withJSONObject: body
                )
            } catch {
                throw .decoding(error.localizedDescription)
            }
        }
        let (data, response) = try await http.send(request)
        try Self.check(response, allowNotModified: allowNotModified)
        return (data, response)
    }

    // MARK: Helpers

    private static func check(
        _ response: HTTPURLResponse,
        allowNotModified: Bool
    ) throws(GitHubError) {
        switch response.statusCode {
        case 200..<300:
            return
        case 304 where allowNotModified:
            return
        case 401:
            throw .notSignedIn
        case 403, 429:
            let limit = rateLimit(response)
            if limit.remaining == 0 { throw .rateLimited(until: limit.reset) }
            throw .http(response.statusCode)
        case 404:
            throw .notFound
        default:
            throw .http(response.statusCode)
        }
    }

    private static func rateLimit(_ response: HTTPURLResponse) -> RateLimit {
        let remaining = response
            .value(forHTTPHeaderField: "x-ratelimit-remaining")
            .flatMap { Int($0) }
        let reset = response
            .value(forHTTPHeaderField: "x-ratelimit-reset")
            .flatMap { TimeInterval($0) }
            .map { Date(timeIntervalSince1970: $0) }
        // Missing headers on a 403/429 mean a secondary limit: wait a minute.
        let limited = response.statusCode == 403 || response.statusCode == 429
        return RateLimit(
            remaining: remaining ?? (limited ? 0 : Int.max),
            reset: reset ?? Date().addingTimeInterval(60)
        )
    }

    private static func decode<T: Decodable>(
        _ type: T.Type,
        _ data: Data
    ) throws(GitHubError) -> T {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        do {
            return try decoder.decode(type, from: data)
        } catch {
            throw .decoding(error.localizedDescription)
        }
    }
}
