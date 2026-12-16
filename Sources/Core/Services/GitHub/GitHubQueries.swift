nonisolated public enum GitHubQueries {
    public static let issues = """
    query($owner: String!, $name: String!) {
      repository(owner: $owner, name: $name) {
        open: issues(first: 100, states: OPEN,
          orderBy: {field: UPDATED_AT, direction: DESC}) {
          nodes { ...F }
        }
        closed: issues(first: 30, states: CLOSED,
          orderBy: {field: UPDATED_AT, direction: DESC}) {
          nodes { ...F }
        }
      }
    }
    fragment F on Issue {
      number id title body state updatedAt
      author { login }
      labels(first: 20) { nodes { name } }
      assignees(first: 10) { nodes { login } }
      status { name }
      closedByPullRequestsReferences(first: 1, includeClosedPrs: true) {
        nodes { number }
      }
    }
    """

    public static let pullRequests = """
    query($owner: String!, $name: String!) {
      repository(owner: $owner, name: $name) {
        pullRequests(first: 20, states: [OPEN, MERGED, CLOSED],
          orderBy: {field: UPDATED_AT, direction: DESC}) {
          nodes {
            number id title headRefName headRefOid isDraft state
            commits(last: 1) {
              nodes { commit { statusCheckRollup { state } } }
            }
            files(first: 100) { totalCount nodes { path } }
            closingIssuesReferences(first: 1) { nodes { number } }
            comments(last: 30) {
              nodes { databaseId author { login } body createdAt }
            }
            reviews(last: 20) {
              nodes {
                databaseId author { login } body state submittedAt
              }
            }
            reviewThreads(first: 50) {
              nodes {
                isResolved
                comments(last: 1) {
                  nodes {
                    databaseId author { login } body createdAt path line
                  }
                }
              }
            }
          }
        }
      }
    }
    """

    public static let planningStatuses = """
    query($owner: String!, $name: String!) {
      repository(owner: $owner, name: $name) {
        planningStatuses(first: 30) { nodes { id name } }
      }
    }
    """

    public static let setIssueStatus = """
    mutation($issueId: ID!, $statusId: ID!) {
      setIssueStatus(input: {issueId: $issueId, statusId: $statusId}) {
        __typename
      }
    }
    """

    public static let readyForReview = """
    mutation($id: ID!) {
      markPullRequestReadyForReview(input: {pullRequestId: $id}) {
        __typename
      }
    }
    """

    public static let convertToDraft = """
    mutation($id: ID!) {
      convertPullRequestToDraft(input: {pullRequestId: $id}) {
        __typename
      }
    }
    """
}
