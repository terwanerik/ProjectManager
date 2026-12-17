import Foundation
@testable import ProjectManager

enum PipelineFixtures {
    static let repository = Repository(
        id: "o/r",
        owner: "o",
        name: "r",
        isPrivate: false,
        defaultBranch: "main"
    )
    static let localPath = "/tmp/pm-local-clone"

    /// The given settings, plus defaults for `ids`, all with a local folder.
    static func settingsWithFolder(
        _ settings: [RepositorySettings],
        for ids: [String] = [repository.id, "o/s"]
    ) -> [RepositorySettings] {
        var result = settings
        for id in ids where !result.contains(where: { $0.repositoryID == id }) {
            result.append(.defaults(for: id))
        }
        return result.map {
            var copy = $0
            copy.localPath = copy.localPath ?? localPath
            return copy
        }
    }

    static let now = Date(timeIntervalSince1970: 1_000_000)

    static func issue(
        _ number: Int,
        status: IssueStatus = .backlog,
        labels: [String] = [],
        author: String = "me"
    ) -> ProjectManager.Issue {
        ProjectManager.Issue(
            number: number,
            nodeID: "n\(number)",
            repositoryID: repository.id,
            title: "Title \(number)",
            body: "Body \(number)",
            author: author,
            status: status,
            labels: labels,
            assignees: [],
            updatedAt: now
        )
    }

    static func pullRequest(
        _ number: Int,
        issue: Int? = 1,
        sha: String = "sha1",
        isDraft: Bool = true,
        checks: CheckState = .none,
        files: [String] = ["Sources/A.swift"],
        feedback: [ProjectManager.Comment] = []
    ) -> PullRequest {
        PullRequest(
            number: number,
            nodeID: "pr\(number)",
            repositoryID: repository.id,
            title: "PR \(number)",
            headBranch: "pm/issue-\(issue ?? 0)",
            headSHA: sha,
            isDraft: isDraft,
            state: .open,
            checks: checks,
            issueNumber: issue,
            changedFiles: files,
            feedback: feedback
        )
    }

    static func run(
        _ role: AgentRole,
        _ state: RunState,
        issue: Int = 1,
        age: TimeInterval = 10
    ) -> AgentRun {
        AgentRun(
            id: UUID(),
            repositoryID: repository.id,
            issueNumber: issue,
            role: role,
            model: .sonnet,
            state: state,
            sessionID: UUID(),
            attempt: 1,
            startedAt: now.addingTimeInterval(-age),
            summary: ""
        )
    }

    static func workflowRun(
        _ id: Int,
        _ role: AgentRole,
        sha: String = "sha1",
        status: WorkflowRunStatus = .completed,
        conclusion: WorkflowConclusion? = .success,
        pullRequest: Int? = nil,
        age: TimeInterval = 100
    ) -> WorkflowRun {
        WorkflowRun(
            id: id,
            repositoryID: repository.id,
            workflowName: role.name,
            workflowPath: ".github/workflows/pm-\(role.rawValue).yml",
            role: role,
            headBranch: "pm/issue-1",
            headSHA: sha,
            status: status,
            conclusion: conclusion,
            url: URL(filePath: "/"),
            createdAt: now.addingTimeInterval(-age),
            pullRequestNumber: pullRequest
        )
    }

    static func comment(
        _ id: Int,
        issue: Int = 1,
        author: String = "me",
        body: String = "Please change this",
        path: String? = nil
    ) -> ProjectManager.Comment {
        ProjectManager.Comment(
            id: id,
            issueNumber: issue,
            author: author,
            body: body,
            createdAt: now.addingTimeInterval(TimeInterval(id)),
            path: path,
            line: path == nil ? nil : 3
        )
    }

    static func snapshot(
        issues: [ProjectManager.Issue] = [],
        comments: [Int: [ProjectManager.Comment]] = [:],
        pullRequests: [PullRequest] = [],
        runs: [AgentRun] = [],
        workflowRuns: [WorkflowRun] = [],
        allowed: Set<String> = ["me"],
        processed: Set<Int> = [],
        settings: RepositorySettings = .defaults(for: repository.id),
        cooldown: TimeInterval = 0
    ) -> PipelineSnapshot {
        PipelineSnapshot(
            repository: repository,
            settings: settings,
            issues: issues,
            comments: comments,
            pullRequests: pullRequests,
            runs: runs,
            workflowRuns: workflowRuns,
            allowedUsers: allowed,
            processedCommentIDs: processed,
            now: now,
            cooldown: cooldown
        )
    }

    static func actions(
        _ snapshot: PipelineSnapshot
    ) -> [PipelineAction] {
        DefaultPipelineEngine().actions(for: snapshot)
    }
}
