import Foundation

extension DemoData {
    public static let codeQuestion = Question(
        id: 9001,
        repositoryID: fieldnote.id,
        issueNumber: 142,
        role: .code,
        prompt: "Fixing the jump changes the saved note format. "
            + "Which do you want?",
        options: [
            "Migrate saved notes (recommended)",
            "Keep the format and round on read"
        ],
        kind: .answer
    )

    public static func issues() -> [String: [Issue]] {
        let tab = fieldnote
        return [
            tab.id: [
                issue(151, "Export a note as PDF", in: tab, status: .backlog,
                      labels: ["enhancement", "ready"], minutesAgo: 20),
                issue(152, "Autosave stalls after a long pause", in: tab,
                      status: .backlog, labels: ["bug"], minutesAgo: 3),
                issue(149, "Document the legacy import format", in: tab,
                      status: .backlog, labels: ["documentation", "ready"],
                      body: "The importer still reads the 2019 format.\n\n"
                        + "Filed by Code from #142",
                      minutesAgo: 95),
                issue(147, "Search loses focus on iPad", in: tab,
                      status: .todo, labels: ["bug", "ready"], minutesAgo: 60),
                issue(144, "Sort notes by edit date", in: tab, status: .todo,
                      labels: ["enhancement", "ready"], minutesAgo: 240),
                issue(142, "Cursor jumps after paste in long notes", in: tab,
                      status: .inProgress,
                      labels: ["bug", "ready", "blocked"],
                      pullRequest: 61, minutesAgo: 9),
                issue(138, "Cache attachments for offline use", in: tab,
                      status: .inProgress, labels: ["enhancement", "ready"],
                      pullRequest: 58, minutesAgo: 12),
                issue(140, "Remember sort order per folder", in: tab,
                      status: .inReview, labels: ["enhancement", "ready"],
                      pullRequest: 59, minutesAgo: 180),
                issue(136, "Show a hint when the folder is empty", in: tab,
                      status: .done, labels: ["enhancement", "ready"],
                      pullRequest: 55, minutesAgo: 2_000),
                issue(131, "Folder path binding crashes", in: tab,
                      status: .done, labels: ["bug", "ready"],
                      pullRequest: 52, minutesAgo: 4_000)
            ],
            fieldnoteSync.id: [
                issue(12, "Sync ignores deletions made offline",
                      in: fieldnoteSync, status: .todo,
                      labels: ["bug", "ready", "blocked"], minutesAgo: 300),
                issue(9, "Version the sync protocol headers",
                      in: fieldnoteSync, status: .backlog,
                      labels: ["enhancement"], minutesAgo: 1_500)
            ]
        ]
    }

    public static func pullRequests() -> [String: [PullRequest]] {
        [
            fieldnote.id: [
                pullRequest(
                    61, "Fix cursor jump on paste", issue: 142, draft: true,
                    checks: .failing, branch: "pm/issue-142"
                ),
                pullRequest(
                    58, "Cache attachments", issue: 138, draft: true,
                    checks: .pending, branch: "pm/issue-138"
                ),
                pullRequest(
                    59, "Remember sort order per folder", issue: 140,
                    draft: false, checks: .passing, branch: "pm/issue-140"
                ),
                pullRequest(
                    55, "Show a hint for empty folders", issue: 136,
                    draft: false, checks: .passing, branch: "pm/issue-136",
                    state: .merged
                ),
                pullRequest(
                    52, "Fix folder path binding", issue: 131, draft: false,
                    checks: .passing, branch: "pm/issue-131",
                    state: .merged
                )
            ]
        ]
    }

    public static func comments() -> [String: [Int: [Comment]]] {
        let question = AgentMarker(role: .code, runID: uuid(5))
            .stamp(codeQuestion.prompt)
        return [
            fieldnote.id: [
                142: [
                    Comment(
                        id: 9001,
                        issueNumber: 142,
                        author: "sam-rivera",
                        body: question,
                        createdAt: ago(minutes: 9)
                    )
                ]
            ]
        ]
    }

    public static func history() -> [String: [Int: [HistoryEvent]]] {
        let events: [(AgentRole, String, Double)] = [
            (.triage, "Added an analysis, marked ready", 240),
            (.code, "Opened draft pull request #61", 200),
            (.build, "Build failed: 2 errors", 180),
            (.triage, "Sent the errors to Code", 120),
            (.code, "Asked you a question", 9)
        ]
        return [
            fieldnote.id: [
                142: events.enumerated().map { index, event in
                    HistoryEvent(
                        id: "142-\(index)",
                        role: event.0,
                        text: event.1,
                        date: ago(minutes: event.2)
                    )
                }
            ]
        ]
    }

    private static func issue(
        _ number: Int,
        _ title: String,
        in repository: Repository,
        status: IssueStatus,
        labels: [String],
        body: String = "Details are in the analysis below.",
        pullRequest: Int? = nil,
        minutesAgo: Double
    ) -> Issue {
        Issue(
            number: number,
            nodeID: "I_\(number)",
            repositoryID: repository.id,
            title: title,
            body: body,
            author: "sam-rivera",
            status: status,
            labels: labels,
            assignees: [],
            pullRequestNumber: pullRequest,
            updatedAt: ago(minutes: minutesAgo)
        )
    }

    private static func pullRequest(
        _ number: Int,
        _ title: String,
        issue: Int,
        draft: Bool,
        checks: CheckState,
        branch: String,
        state: PullRequestState = .open
    ) -> PullRequest {
        PullRequest(
            number: number,
            nodeID: "PR_\(number)",
            repositoryID: fieldnote.id,
            title: title,
            headBranch: branch,
            headSHA: "a1b2c3d\(number)",
            isDraft: draft,
            state: state,
            checks: checks,
            issueNumber: issue
        )
    }
}
