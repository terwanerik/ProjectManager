import Foundation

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
    /// Points an open pull request at another base branch.
    func updatePullRequestBase(
        _ number: Int,
        base: String,
        in repository: Repository
    ) async throws(GitHubError)
    func closeIssue(
        _ number: Int,
        reason: IssueCloseReason,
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
    func defaultBranch(
        of repository: Repository
    ) async throws(GitHubError) -> BranchHead
    /// An already existing branch counts as created.
    func createBranch(
        _ name: String,
        at sha: String,
        in repository: Repository
    ) async throws(GitHubError)
    /// The blob sha of a file on a branch, nil when it does not exist.
    func fileSHA(
        _ path: String,
        branch: String,
        in repository: Repository
    ) async throws(GitHubError) -> String?
    func putFile(
        _ path: String,
        contents: String,
        message: String,
        branch: String,
        sha: String?,
        in repository: Repository
    ) async throws(GitHubError)
    /// Returns the open pull request's URL when one already exists.
    func openPullRequest(
        title: String,
        body: String,
        head: String,
        base: String,
        in repository: Repository
    ) async throws(GitHubError) -> URL
    // Deliberately absent: merge, close, assign.
}
