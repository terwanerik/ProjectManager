import Foundation

// Wire shapes of GitHub's answers. Kept apart from the Core models.

nonisolated public struct GraphQLEnvelope<
    T: Decodable & Sendable
>: Decodable, Sendable {
    nonisolated public struct Failure: Decodable, Sendable {
        public let message: String
        public let type: String?
    }

    public let data: T?
    public let errors: [Failure]?
}

nonisolated public struct LoginDTO: Decodable, Sendable {
    public let login: String
}

nonisolated public struct NameDTO: Decodable, Sendable {
    public let name: String
}

nonisolated public struct NodesDTO<
    T: Decodable & Sendable
>: Decodable, Sendable {
    public let nodes: [T]
}

nonisolated public struct NumberDTO: Decodable, Sendable {
    public let number: Int
}

nonisolated public struct IssuesQueryDTO: Decodable, Sendable {
    nonisolated public struct Repo: Decodable, Sendable {
        public let open: NodesDTO<IssueNodeDTO>
        public let closed: NodesDTO<IssueNodeDTO>
    }

    public let repository: Repo
}

nonisolated public struct IssueNodeDTO: Decodable, Sendable {
    public let number: Int
    public let id: String
    public let title: String
    public let body: String
    public let state: String
    public let author: LoginDTO?
    public let labels: NodesDTO<NameDTO>
    public let assignees: NodesDTO<LoginDTO>
    public let updatedAt: Date
    public let status: NameDTO?
    public let closedByPullRequestsReferences: NodesDTO<NumberDTO>?

    public func issue(in repositoryID: String) -> Issue {
        let status = status.map { IssueStatus(gitHubName: $0.name) }
            ?? (state == "CLOSED" ? .done : .backlog)
        return Issue(
            number: number,
            nodeID: id,
            repositoryID: repositoryID,
            title: title,
            body: body,
            author: author?.login ?? "ghost",
            status: status,
            labels: labels.nodes.map(\.name),
            assignees: assignees.nodes.map(\.login),
            pullRequestNumber: closedByPullRequestsReferences?.nodes.first?
                .number,
            updatedAt: updatedAt
        )
    }
}

nonisolated public struct PullRequestsQueryDTO: Decodable, Sendable {
    nonisolated public struct Repo: Decodable, Sendable {
        public let pullRequests: NodesDTO<PullRequestNodeDTO>
    }

    public let repository: Repo
}

nonisolated public struct PullRequestNodeDTO: Decodable, Sendable {
    nonisolated public struct Path: Decodable, Sendable {
        public let path: String
    }

    nonisolated public struct CommitNode: Decodable, Sendable {
        nonisolated public struct Commit: Decodable, Sendable {
            nonisolated public struct Rollup: Decodable, Sendable {
                public let state: String
            }

            public let statusCheckRollup: Rollup?
        }

        public let commit: Commit
    }

    public let number: Int
    public let id: String
    public let title: String
    public let headRefName: String
    public let headRefOid: String
    public let isDraft: Bool
    public let state: String
    public let commits: NodesDTO<CommitNode>
    nonisolated public struct Files: Decodable, Sendable {
        public let totalCount: Int?
        public let nodes: [Path]
    }

    public let files: Files?
    public let closingIssuesReferences: NodesDTO<NumberDTO>?

    public func pullRequest(in repositoryID: String) -> PullRequest {
        var changedFiles = files?.nodes.map(\.path) ?? []
        // Fail closed: files past the first 100 are unseen, so make the
        // workflow guard ask for approval.
        if let total = files?.totalCount, total > changedFiles.count {
            changedFiles.append(".github/<more files than listed>")
        }
        return PullRequest(
            number: number,
            nodeID: id,
            repositoryID: repositoryID,
            title: title,
            headBranch: headRefName,
            headSHA: headRefOid,
            isDraft: isDraft,
            state: PullRequestState(rawValue: state.lowercased()) ?? .open,
            checks: Self.checks(commits.nodes.first?.commit.statusCheckRollup?
                .state),
            issueNumber: closingIssuesReferences?.nodes.first?.number,
            changedFiles: changedFiles
        )
    }

    public static func checks(_ state: String?) -> CheckState {
        switch state {
        case "SUCCESS": .passing
        case "FAILURE", "ERROR": .failing
        case "PENDING", "EXPECTED": .pending
        default: .none
        }
    }
}

nonisolated public struct StatusesQueryDTO: Decodable, Sendable {
    nonisolated public struct Status: Decodable, Sendable {
        public let id: String
        public let name: String
    }

    nonisolated public struct Repo: Decodable, Sendable {
        public let planningStatuses: NodesDTO<Status>
    }

    public let repository: Repo
}

nonisolated public struct EmptyMutationDTO: Decodable, Sendable {}

nonisolated public struct RestCommentDTO: Decodable, Sendable {
    public let id: Int
    public let user: LoginDTO?
    public let body: String?
    public let createdAt: Date

    public func comment(on issue: Int) -> Comment {
        Comment(
            id: id,
            issueNumber: issue,
            author: user?.login ?? "ghost",
            body: body ?? "",
            createdAt: createdAt
        )
    }
}

nonisolated public struct RestRepositoryDTO: Decodable, Sendable {
    public let fullName: String
    public let name: String
    public let owner: LoginDTO
    public let `private`: Bool
    public let defaultBranch: String
}

nonisolated public struct RestIssueDTO: Decodable, Sendable {
    public let number: Int
    public let nodeId: String
    public let title: String
    public let body: String?
    public let user: LoginDTO?
    public let labels: [NameDTO]
    public let assignees: [LoginDTO]
    public let updatedAt: Date
}
