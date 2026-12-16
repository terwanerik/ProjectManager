import Foundation

extension DemoData {
    public static let codeQuestion = Question(
        id: 9001,
        repositoryID: tabBook.id,
        issueNumber: 142,
        role: .code,
        prompt: "Fixing the drift changes the saved tempo format. "
            + "Which do you want?",
        options: [
            "Migrate saved tempos (recommended)",
            "Keep the format and round on read"
        ],
        kind: .answer
    )

    public static func issues() -> [String: [Issue]] {
        let tab = tabBook
        return [
            tab.id: [
                issue(151, "Export a tab as PDF", in: tab, status: .backlog,
                      labels: ["enhancement", "ready"], minutesAgo: 20),
                issue(152, "Metronome drifts after a long pause", in: tab,
                      status: .backlog, labels: ["bug"], minutesAgo: 3),
                issue(149, "Document the legacy import format", in: tab,
                      status: .backlog, labels: ["documentation", "ready"],
                      body: "The importer still reads the 2019 format.\n\n"
                        + "Filed by Code from #142",
                      minutesAgo: 95),
                issue(147, "Search loses focus on iPad", in: tab,
                      status: .todo, labels: ["bug", "ready"], minutesAgo: 60),
                issue(144, "Sort albums by year", in: tab, status: .todo,
                      labels: ["enhancement", "ready"], minutesAgo: 240),
                issue(142, "Autoscroll drifts from the click", in: tab,
                      status: .inProgress,
                      labels: ["bug", "ready", "blocked"],
                      pullRequest: 61, minutesAgo: 9),
                issue(138, "Cache album art for offline use", in: tab,
                      status: .inProgress, labels: ["enhancement", "ready"],
                      pullRequest: 58, minutesAgo: 12),
                issue(140, "Remember transpose per tab", in: tab,
                      status: .inReview, labels: ["enhancement", "ready"],
                      pullRequest: 59, minutesAgo: 180),
                issue(136, "Show the key when there is no capo", in: tab,
                      status: .done, labels: ["enhancement", "ready"],
                      pullRequest: 55, minutesAgo: 2_000),
                issue(131, "Library path binding crashes", in: tab,
                      status: .done, labels: ["bug", "ready"],
                      pullRequest: 52, minutesAgo: 4_000)
            ],
            commons.id: [
                issue(12, "Snapshot diff ignores the alpha channel",
                      in: commons, status: .todo,
                      labels: ["bug", "ready", "blocked"], minutesAgo: 300),
                issue(9, "Name references per color scheme", in: commons,
                      status: .backlog, labels: ["enhancement"],
                      minutesAgo: 1_500)
            ]
        ]
    }

    public static func pullRequests() -> [String: [PullRequest]] {
        [
            tabBook.id: [
                pullRequest(
                    61, "Fix autoscroll drift", issue: 142, draft: true,
                    checks: .failing, branch: "issue/142-autoscroll",
                    files: [
                        "Sources/Core/Services/ScrollClock.swift",
                        "Sources/Features/Player/PlayerViewModel.swift",
                        "Sources/Core/Models/SavedTempo.swift"
                    ]
                ),
                pullRequest(
                    58, "Cache album art", issue: 138, draft: true,
                    checks: .pending, branch: "issue/138-album-art",
                    files: ["Sources/Core/Services/ArtCache.swift"]
                ),
                pullRequest(
                    59, "Remember transpose per tab", issue: 140, draft: false,
                    checks: .passing, branch: "issue/140-transpose",
                    files: ["Sources/Features/Tab/TabViewModel.swift"]
                ),
                pullRequest(
                    55, "Show the key without a capo", issue: 136, draft: false,
                    checks: .passing, branch: "issue/136-key", state: .merged,
                    files: ["Sources/Features/Tab/KeyLabel.swift"]
                ),
                pullRequest(
                    52, "Fix library path binding", issue: 131, draft: false,
                    checks: .passing, branch: "issue/131-library",
                    state: .merged,
                    files: ["Sources/Features/Library/PathField.swift"]
                )
            ]
        ]
    }

    public static func comments() -> [String: [Int: [Comment]]] {
        let question = AgentMarker(role: .code, runID: uuid(5))
            .stamp(codeQuestion.prompt)
        return [
            tabBook.id: [
                142: [
                    Comment(
                        id: 9001,
                        issueNumber: 142,
                        author: "terwanerik",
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
            tabBook.id: [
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
            author: "terwanerik",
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
        state: PullRequestState = .open,
        files: [String]
    ) -> PullRequest {
        PullRequest(
            number: number,
            nodeID: "PR_\(number)",
            repositoryID: tabBook.id,
            title: title,
            headBranch: branch,
            headSHA: "a1b2c3d\(number)",
            isDraft: draft,
            state: state,
            checks: checks,
            issueNumber: issue,
            changedFiles: files
        )
    }
}
