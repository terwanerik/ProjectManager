import Foundation

public actor MockGitHubService: GitHubService {
    public var user: String
    public var repositoryList: [Repository]
    public var issueLists: [String: [Issue]]
    public var commentLists: [String: [Int: [Comment]]]
    public var pullRequestLists: [String: [PullRequest]]
    public var collaboratorLists: [String: [String]]
    /// When true, `issues(in:etag:)` answers "not modified".
    public var notModified = false
    public var error: GitHubError?
    /// Fails only `comments(on:in:)`.
    public var commentsError: GitHubError?
    /// Fails only `closeIssue(...)`.
    public var closeError: GitHubError?
    /// Fails only `postComment(...)`.
    public var postCommentError: GitHubError?
    /// Fails only `putFile(...)`.
    public var putFileError: GitHubError?
    /// Awaited by `issues(in:etag:)`, to hold a sync open.
    public var issuesGate: (@Sendable () async -> Void)?
    /// Awaited by `currentUser()`, to hold an account load open.
    public var currentUserGate: (@Sendable () async -> Void)?
    public var branchHead = BranchHead(name: "main", sha: "base-sha")
    public var pullRequestURL = URL(string: "https://github.com/o/r/pull/1")!
    public private(set) var calls: [String] = []
    /// The ETag passed to each `issues(in:etag:)` call.
    public private(set) var issueETags: [String?] = []

    public init(
        user: String = "sam-rivera",
        repositories: [Repository] = [],
        issues: [String: [Issue]] = [:],
        comments: [String: [Int: [Comment]]] = [:],
        pullRequests: [String: [PullRequest]] = [:],
        collaborators: [String: [String]] = [:]
    ) {
        self.user = user
        self.repositoryList = repositories
        self.issueLists = issues
        self.commentLists = comments
        self.pullRequestLists = pullRequests
        self.collaboratorLists = collaborators
    }

    public func setUser(_ user: String) { self.user = user }
    public func setRepositories(_ value: [Repository]) {
        repositoryList = value
    }
    public func setIssues(_ value: [Issue], for repositoryID: String) {
        issueLists[repositoryID] = value
    }
    public func setComments(
        _ value: [Int: [Comment]],
        for repositoryID: String
    ) {
        commentLists[repositoryID] = value
    }
    public func setPullRequests(
        _ value: [PullRequest],
        for repositoryID: String
    ) {
        pullRequestLists[repositoryID] = value
    }
    public func setCollaborators(_ value: [String], for repositoryID: String) {
        collaboratorLists[repositoryID] = value
    }
    public func setNotModified(_ value: Bool) { notModified = value }
    public func setError(_ error: GitHubError?) { self.error = error }
    public func setCommentsError(_ error: GitHubError?) {
        commentsError = error
    }
    public func setCloseError(_ error: GitHubError?) {
        closeError = error
    }
    public func setPostCommentError(_ error: GitHubError?) {
        postCommentError = error
    }
    public func setPutFileError(_ error: GitHubError?) {
        putFileError = error
    }

    public func setIssuesGate(_ gate: (@Sendable () async -> Void)?) {
        issuesGate = gate
    }

    public func setCurrentUserGate(_ gate: (@Sendable () async -> Void)?) {
        currentUserGate = gate
    }

    public func currentUser() async throws(GitHubError) -> String {
        try record("currentUser")
        await currentUserGate?()
        return user
    }

    public func repositories() async throws(GitHubError) -> [Repository] {
        try record("repositories")
        return repositoryList
    }

    public func repository(
        _ id: String
    ) async throws(GitHubError) -> Repository {
        try record("repository \(id)")
        guard
            let found = repositoryList.first(where: {
                $0.id.lowercased() == id.lowercased()
            })
        else { throw .notFound }
        return found
    }

    public func issues(
        in repository: Repository,
        etag: String?
    ) async throws(GitHubError) -> IssuePage {
        issueETags.append(etag)
        try record("issues \(repository.id)")
        await issuesGate?()
        return IssuePage(
            issues: notModified ? nil : issueLists[repository.id] ?? [],
            etag: "mock-etag",
            rateLimit: RateLimit(remaining: 5000, reset: .distantFuture)
        )
    }

    public func comments(
        on issue: Int,
        in repository: Repository
    ) async throws(GitHubError) -> [Comment] {
        try record("comments \(repository.id)#\(issue)")
        if let commentsError { throw commentsError }
        return commentLists[repository.id]?[issue] ?? []
    }

    public func pullRequests(
        in repository: Repository
    ) async throws(GitHubError) -> [PullRequest] {
        try record("pullRequests \(repository.id)")
        return pullRequestLists[repository.id] ?? []
    }

    public func collaborators(
        in repository: Repository
    ) async throws(GitHubError) -> [String] {
        try record("collaborators \(repository.id)")
        return collaboratorLists[repository.id] ?? [user]
    }

    public func setStatus(
        _ status: IssueStatus,
        of issue: Issue
    ) async throws(GitHubError) {
        try record("setStatus \(issue.repositoryID)#\(issue.number) \(status)")
        mutate(issue.repositoryID, issue.number) { $0.status = status }
    }

    public func addLabel(
        _ label: String,
        to issue: Int,
        in repository: Repository
    ) async throws(GitHubError) {
        try record("addLabel \(repository.id)#\(issue) \(label)")
        mutate(repository.id, issue) {
            if !$0.labels.contains(label) { $0.labels.append(label) }
        }
    }

    public func removeLabel(
        _ label: String,
        from issue: Int,
        in repository: Repository
    ) async throws(GitHubError) {
        try record("removeLabel \(repository.id)#\(issue) \(label)")
        mutate(repository.id, issue) { $0.labels.removeAll { $0 == label } }
    }

    public func updatePullRequestBase(
        _ number: Int,
        base: String,
        in repository: Repository
    ) async throws(GitHubError) {
        try record("updatePullRequestBase \(repository.id)#\(number) \(base)")
        for index in pullRequestLists[repository.id]?.indices ?? 0..<0
        where pullRequestLists[repository.id]?[index].number == number {
            pullRequestLists[repository.id]?[index].baseBranch = base
        }
    }

    public func closeIssue(
        _ number: Int,
        reason: IssueCloseReason,
        in repository: Repository
    ) async throws(GitHubError) {
        try record("closeIssue \(repository.id)#\(number) \(reason.rawValue)")
        if let closeError { throw closeError }
    }

    public func postComment(
        _ body: String,
        on issue: Int,
        in repository: Repository
    ) async throws(GitHubError) -> Comment {
        try record("postComment \(repository.id)#\(issue)")
        if let postCommentError { throw postCommentError }
        let existing = commentLists[repository.id]?[issue] ?? []
        let comment = Comment(
            id: (existing.map(\.id).max() ?? 0) + 1,
            issueNumber: issue,
            author: user,
            body: body,
            createdAt: Date()
        )
        commentLists[repository.id, default: [:]][issue, default: []]
            .append(comment)
        return comment
    }

    public func replyToReviewComment(
        _ body: String,
        commentID: Int,
        pullRequest: Int,
        in repository: Repository
    ) async throws(GitHubError) {
        try record(
            "replyToReviewComment \(repository.id)#\(pullRequest) "
                + "\(commentID): \(body)"
        )
    }

    public func createIssue(
        title: String,
        body: String,
        in repository: Repository
    ) async throws(GitHubError) -> Issue {
        try record("createIssue \(repository.id)")
        let number = (issueLists[repository.id]?.map(\.number).max() ?? 0) + 1
        let issue = Issue(
            number: number,
            nodeID: "mock-\(number)",
            repositoryID: repository.id,
            title: title,
            body: body,
            author: user,
            status: .backlog,
            labels: [],
            assignees: [],
            pullRequestNumber: nil,
            updatedAt: Date()
        )
        issueLists[repository.id, default: []].append(issue)
        return issue
    }

    public func defaultBranch(
        of repository: Repository
    ) async throws(GitHubError) -> BranchHead {
        try record("defaultBranch \(repository.id)")
        return branchHead
    }

    public func createBranch(
        _ name: String,
        at sha: String,
        in repository: Repository
    ) async throws(GitHubError) {
        try record("createBranch \(repository.id) \(name) \(sha)")
    }

    public func fileSHA(
        _ path: String,
        branch: String,
        in repository: Repository
    ) async throws(GitHubError) -> String? {
        try record("fileSHA \(repository.id) \(branch) \(path)")
        return nil
    }

    public func putFile(
        _ path: String,
        contents: String,
        message: String,
        branch: String,
        sha: String?,
        in repository: Repository
    ) async throws(GitHubError) {
        try record("putFile \(repository.id) \(branch) \(path)")
        if let putFileError { throw putFileError }
    }

    public func openPullRequest(
        title: String,
        body: String,
        head: String,
        base: String,
        in repository: Repository
    ) async throws(GitHubError) -> URL {
        try record("openPullRequest \(repository.id) \(head) -> \(base)")
        return pullRequestURL
    }

    private func record(_ call: String) throws(GitHubError) {
        calls.append(call)
        if let error { throw error }
    }

    private func mutate(
        _ repositoryID: String,
        _ number: Int,
        _ change: (inout Issue) -> Void
    ) {
        guard
            let index = issueLists[repositoryID]?
                .firstIndex(where: { $0.number == number })
        else { return }
        // Force unwrap is safe: the guard above found the repository's list.
        change(&issueLists[repositoryID]![index])
    }
}
