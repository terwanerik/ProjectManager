nonisolated public protocol GitHubService: Sendable {
    func currentUser() async throws(GitHubError) -> String
    func repositories() async throws(GitHubError) -> [Repository]
    func repository(_ id: String) async throws(GitHubError) -> Repository
    func issues(
        in repository: Repository,
        etag: String?
    ) async throws(GitHubError) -> IssuePage
    func comments(
        on issue: Int,
        in repository: Repository
    ) async throws(GitHubError) -> [Comment]
    func pullRequests(
        in repository: Repository
    ) async throws(GitHubError) -> [PullRequest]
    func collaborators(
        in repository: Repository
    ) async throws(GitHubError) -> [String]
    func setStatus(
        _ status: IssueStatus,
        of issue: Issue
    ) async throws(GitHubError)
    func addLabel(
        _ label: String,
        to issue: Int,
        in repository: Repository
    ) async throws(GitHubError)
    func removeLabel(
        _ label: String,
        from issue: Int,
        in repository: Repository
    ) async throws(GitHubError)
    func postComment(
        _ body: String,
        on issue: Int,
        in repository: Repository
    ) async throws(GitHubError) -> Comment
    func replyToReviewComment(
        _ body: String,
        commentID: Int,
        pullRequest: Int,
        in repository: Repository
    ) async throws(GitHubError)
    func createIssue(
        title: String,
        body: String,
        in repository: Repository
    ) async throws(GitHubError) -> Issue
    func setReadyForReview(
        _ pullRequest: PullRequest
    ) async throws(GitHubError)
    func convertToDraft(
        _ pullRequest: PullRequest
    ) async throws(GitHubError)
    // Deliberately absent: merge, close, assign.
}
