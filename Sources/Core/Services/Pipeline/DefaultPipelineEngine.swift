import Foundation

/// The relay from `pipeline.md` as pure rules over a snapshot.
nonisolated public struct DefaultPipelineEngine: PipelineEngine {
    public init() {}

    public func actions(for snapshot: PipelineSnapshot) -> [PipelineAction] {
        var pass = PipelinePass(snapshot)
        pass.evaluate()
        return pass.actions
    }
}

nonisolated private struct PipelinePass {
    let snapshot: PipelineSnapshot
    let runs: [AgentRun]
    let allowed: Set<String>
    /// Issues that have, or just got, an active run.
    var busy: Set<Int>
    /// One agent per repository: false while one runs, after this pass
    /// started one, during the cooldown, and while usage is over the limit.
    var canStart: Bool
    var actions: [PipelineAction] = []

    init(_ snapshot: PipelineSnapshot) {
        self.snapshot = snapshot
        let runs = snapshot.runs.filter {
            $0.repositoryID == snapshot.repository.id
        }
        self.runs = runs
        self.allowed = Set(snapshot.allowedUsers.map { $0.lowercased() })
        let active = runs.filter { $0.state.isActive }
        self.busy = Set(active.compactMap(\.issueNumber))
        let lastSuccess = runs.filter { $0.state == .succeeded }
            .compactMap(\.endedAt).max()
        let isCoolingDown = lastSuccess.map {
            snapshot.now.timeIntervalSince($0) < snapshot.cooldown
        } ?? false
        self.canStart = active.isEmpty && !isCoolingDown
            && !snapshot.usageBlocked
    }

    mutating func evaluate() {
        stopTimedOutRuns()
        // Also while paused: it starts no agent.
        cleanUpMerged()
        guard !snapshot.settings.isPaused else { return }
        triageUntriagedIssues()
        startCode()
        moveToReview()
        for pullRequest in snapshot.pullRequests
        where pullRequest.state == .open {
            if !processFeedback(of: pullRequest) {
                fixConflicts(of: pullRequest)
            }
        }
        processComments()
    }

    // MARK: Rule 1

    private mutating func stopTimedOutRuns() {
        let limit = Double(snapshot.settings.timeLimitMinutes * 60)
        for run in runs where run.state.isActive {
            let start = run.resumedAt ?? run.startedAt
            if snapshot.now.timeIntervalSince(start) > limit {
                actions.append(.stopRun(run.id))
            }
        }
    }

    // MARK: Cleanup

    private mutating func cleanUpMerged() {
        for pullRequest in snapshot.pullRequests
        where pullRequest.state == .merged {
            guard
                let issue = pullRequest.issueNumber,
                !busy.contains(issue),
                !snapshot.cleanedPullRequests.contains(pullRequest.number)
            else { continue }
            // Children of a stack go back to the default branch first;
            // deleting the branch under them would close their pull
            // requests.
            let children = snapshot.pullRequests.filter {
                $0.state == .open
                    && $0.baseBranch == pullRequest.headBranch
            }
            for child in children {
                actions.append(
                    .retarget(
                        pullRequest: child.number,
                        base: snapshot.repository.defaultBranch
                    )
                )
            }
            guard children.isEmpty else { continue }
            actions.append(
                .cleanUp(
                    issue: issue,
                    pullRequest: pullRequest.number,
                    branch: pullRequest.headBranch,
                    mergedHead: pullRequest.headSHA
                )
            )
        }
    }

    // MARK: Rules 2 to 4

    private func isAllowed(_ issue: Issue) -> Bool {
        allowed.contains(issue.author.lowercased())
    }

    private func runs(_ role: AgentRole, for issue: Int) -> [AgentRun] {
        runs.filter { $0.role == role && $0.issueNumber == issue }
    }

    private func codeAttempts(for issue: Int) -> Int {
        CodeAttempts.count(
            runs: runs,
            issue: issue,
            comments: snapshot.comments[issue] ?? [],
            feedback: snapshot.pullRequests
                .filter { $0.issueNumber == issue }
                .flatMap(\.feedback),
            allowedUsers: allowed
        )
    }

    private func isHumanInput(_ comment: Comment) -> Bool {
        !comment.isFromAgent && allowed.contains(comment.author.lowercased())
    }

    /// An unprocessed comment of an allowed user goes to Triage before
    /// Code starts, so that an answer such as "skip this" is read first.
    private func hasPendingComment(on issue: Int) -> Bool {
        (snapshot.comments[issue] ?? []).contains {
            isHumanInput($0)
                && !snapshot.processedCommentIDs.contains($0.id)
        }
    }

    private mutating func start(
        _ role: AgentRole,
        issue: Int,
        task: AgentTask
    ) {
        actions.append(.startAgent(role, issue: issue, task: task))
        busy.insert(issue)
        canStart = false
    }

    private mutating func triageUntriagedIssues() {
        for issue in snapshot.issues
        where issue.status == .backlog || issue.status == .todo {
            let triages = runs(.triage, for: issue.number)
            guard
                canStart,
                isAllowed(issue),
                !issue.isReady,
                !busy.contains(issue.number),
                // A failed triage (e.g. the agent never started) is retried.
                triages.allSatisfy({ $0.state == .failed }),
                triages.count < snapshot.settings.attemptLimit
            else { continue }
            start(.triage, issue: issue.number, task: .triageNew)
        }
    }

    /// A stalled issue (In progress, but no agent and no pull request) goes
    /// first: it was already started.
    private mutating func startCode() {
        let stalled = snapshot.issues.filter { $0.status == .inProgress }
        let todo = TodoQueue.ordered(
            snapshot.issues.filter { $0.status == .todo },
            by: snapshot.settings.queueOrder ?? [],
            stacks: stacks
        )
        for issue in stalled + todo {
            switch stackGate(for: issue) {
            case .go:
                break
            case .wait:
                continue
            case .closed(let parent):
                if isAllowed(issue), !issue.isBlocked {
                    commentAndBlock(
                        issue,
                        role: .code,
                        text: PipelineText.stackParentClosed(
                            issue: issue.number,
                            parent: parent
                        )
                    )
                }
                continue
            }
            guard
                isAllowed(issue),
                issue.isReady,
                !issue.isBlocked,
                !busy.contains(issue.number),
                issue.pullRequestNumber == nil,
                !snapshot.pullRequests.contains(where: {
                    $0.issueNumber == issue.number
                })
            else { continue }
            guard !hasPendingComment(on: issue.number) else { continue }
            let attempts = codeAttempts(for: issue.number)
            guard attempts < snapshot.settings.attemptLimit else {
                commentAndBlock(
                    issue,
                    role: .code,
                    text: PipelineText.attemptLimit(issue: issue.number)
                )
                continue
            }
            guard canStart else { continue }
            if issue.status != .inProgress {
                actions.append(.setStatus(issue: issue.number, .inProgress))
            }
            start(
                .code,
                issue: issue.number,
                task: .code(
                    brief: nil,
                    commentID: nil,
                    baseBranch: stackBaseBranch(for: issue.number)
                )
            )
            return
        }
    }

    private var stacks: [IssueStack] { snapshot.settings.stacks ?? [] }

    /// The parent's branch while its pull request is open; nil for the
    /// default branch.
    private func stackBaseBranch(for issue: Int) -> String? {
        let base = StackBase.branch(
            for: issue,
            stacks: stacks,
            pullRequests: snapshot.pullRequests,
            defaultBranch: snapshot.repository.defaultBranch
        )
        return base == snapshot.repository.defaultBranch ? nil : base
    }

    private enum StackGate {
        case go
        case wait
        case closed(parent: Int)
    }

    /// A stacked issue starts once its parent has an open or merged
    /// pull request.
    private func stackGate(for issue: Issue) -> StackGate {
        guard let parent = IssueStack.parent(of: issue.number, in: stacks)
        else { return .go }
        if let pullRequest = StackBase.parentPullRequest(
            of: parent,
            in: snapshot.pullRequests
        ) {
            switch pullRequest.state {
            case .merged:
                return .go
            case .closed:
                return .closed(parent: parent)
            case .open:
                return busy.contains(parent) ? .wait : .go
            }
        }
        // A parent that is gone (closed without a pull request) no
        // longer holds the child back.
        guard
            let parentIssue = snapshot.issues.first(where: {
                $0.number == parent
            }),
            !parentIssue.status.isClosed
        else { return .go }
        return .wait
    }

    /// An issue with an open pull request and no active run is In review.
    private mutating func moveToReview() {
        for issue in snapshot.issues
        where issue.status == .todo || issue.status == .inProgress {
            guard
                !busy.contains(issue.number),
                snapshot.pullRequests.contains(where: {
                    $0.issueNumber == issue.number && $0.state == .open
                })
            else { continue }
            actions.append(.setStatus(issue: issue.number, .inReview))
        }
    }

    private mutating func commentAndBlock(
        _ issue: Issue,
        role: AgentRole,
        text: String
    ) {
        actions.append(
            .comment(issue: issue.number, role: role, text: text)
        )
        actions.append(.addLabel(issue: issue.number, IssueLabel.blocked))
    }

    // MARK: Review feedback

    /// True when the pull request has feedback a Code run takes (now, or
    /// once the repository is free), so nothing else should happen to it.
    private mutating func processFeedback(
        of pullRequest: PullRequest
    ) -> Bool {
        guard
            let number = pullRequest.issueNumber,
            let issue = snapshot.issues.first(where: { $0.number == number }),
            isAllowed(issue),
            // The driver only checks out the app's own branch.
            !pullRequest.isFromFork,
            pullRequest.headBranch == IssueBranch.name(for: number)
        else { return false }
        let pending = pullRequest.feedback
            .filter { !snapshot.processedCommentIDs.contains($0.id) }
            .sorted { $0.createdAt < $1.createdAt }
        var remaining: [Comment] = []
        for item in pending {
            if item.isFromAgent
                || !allowed.contains(item.author.lowercased())
            {
                actions.append(.markProcessed(commentID: item.id))
            } else {
                remaining.append(item)
            }
        }
        guard
            !remaining.isEmpty,
            !busy.contains(number)
        else { return false }
        guard !hasPendingComment(on: number) else { return true }
        guard codeAttempts(for: number) < snapshot.settings.attemptLimit
        else {
            if !issue.isBlocked {
                commentAndBlock(
                    issue,
                    role: .code,
                    text: PipelineText.attemptLimit(issue: number)
                )
            }
            return true
        }
        guard canStart else { return true }
        // Your review feedback counts as the answer to what was open.
        if issue.isBlocked {
            actions.append(
                .removeLabel(issue: number, IssueLabel.blocked)
            )
        }
        if issue.status != .inProgress {
            actions.append(.setStatus(issue: number, .inProgress))
        }
        let ids = remaining.map(\.id)
        start(
            .code,
            issue: number,
            task: .prFeedback(
                pullRequest: pullRequest.number,
                baseBranch: pullRequest.baseBranch,
                commentIDs: ids
            )
        )
        return true
    }

    // MARK: Merge conflicts

    /// Code merges the base branch into a conflicting pull request. Never
    /// for `.unknown`: GitHub reports that while it recalculates.
    private mutating func fixConflicts(of pullRequest: PullRequest) {
        guard
            pullRequest.mergeable == .conflicting,
            !pullRequest.isFromFork,
            let number = pullRequest.issueNumber,
            pullRequest.headBranch == IssueBranch.name(for: number),
            let issue = snapshot.issues.first(where: { $0.number == number }),
            isAllowed(issue),
            !issue.isBlocked,
            !busy.contains(number),
            !hasPendingComment(on: number)
        else { return }
        guard codeAttempts(for: number) < snapshot.settings.attemptLimit
        else {
            commentAndBlock(
                issue,
                role: .code,
                text: PipelineText.attemptLimit(issue: number)
            )
            return
        }
        guard canStart else { return }
        if issue.status != .inProgress {
            actions.append(.setStatus(issue: number, .inProgress))
        }
        start(
            .code,
            issue: number,
            task: .fixConflicts(
                pullRequest: pullRequest.number,
                baseBranch: pullRequest.baseBranch
            )
        )
    }

    // MARK: Rule 8

    private mutating func processComments() {
        for issue in snapshot.issues {
            let comments = (snapshot.comments[issue.number] ?? [])
                .sorted { $0.createdAt < $1.createdAt }
            for comment in comments
            where !snapshot.processedCommentIDs.contains(comment.id) {
                if comment.isFromAgent
                    || !allowed.contains(comment.author.lowercased())
                    || issue.status.isClosed
                {
                    actions.append(.markProcessed(commentID: comment.id))
                } else if busy.contains(issue.number) {
                    continue
                } else if triageAttempts(for: comment.id, on: issue)
                    >= snapshot.settings.attemptLimit
                {
                    handleCommentLimit(comment, among: comments, on: issue)
                } else if canStart {
                    // Your reply counts as the answer to what was open.
                    if issue.isBlocked {
                        actions.append(
                            .removeLabel(
                                issue: issue.number,
                                IssueLabel.blocked
                            )
                        )
                    }
                    start(
                        .triage,
                        issue: issue.number,
                        task: .triageComment(commentID: comment.id)
                    )
                }
            }
        }
    }

    /// Triage runs for this comment, in any state.
    private func triageAttempts(for commentID: Int, on issue: Issue) -> Int {
        runs(.triage, for: issue.number).filter {
            $0.task == .triageComment(commentID: commentID)
        }.count
    }

    /// A newer comment of the user replaces the old one; otherwise comment.
    /// The comment stays pending, so the app comments again if the label
    /// could not be added.
    private mutating func handleCommentLimit(
        _ comment: Comment,
        among comments: [Comment],
        on issue: Issue
    ) {
        if comments.contains(where: {
            isHumanInput($0) && $0.createdAt > comment.createdAt
        }) {
            actions.append(.markProcessed(commentID: comment.id))
            return
        }
        guard !issue.isBlocked else { return }
        commentAndBlock(
            issue,
            role: .triage,
            text: PipelineText.commentLimit(issue: issue.number)
        )
    }
}

nonisolated public enum PipelineText {
    public static func noDecision(issue: Int) -> String {
        String(
            localized: "Pipeline.Comment.NoDecision",
            defaultValue: """
                Triage read your comment on #\(issue) but did not decide \
                what to do, so I stopped. Reply here to say how it should \
                continue, or close the issue.
                """
        )
    }

    public static func commentLimit(issue: Int) -> String {
        String(
            localized: "Pipeline.Comment.CommentLimit",
            defaultValue: """
                Your comment on #\(issue) could not be handled after \
                several attempts, so I stopped. Reply here to say how it \
                should continue, or close the issue.
                """
        )
    }

    public static func otherPullRequest(
        number: Int,
        branch: String
    ) -> String {
        String(
            localized: "Pipeline.Comment.OtherPullRequest",
            defaultValue: """
                This needs a code change, but pull request #\(number) \
                (`\(branch)`) is already open for this issue, so I did \
                not start a second one. Make the change there, or close \
                that pull request and comment here again.
                """
        )
    }

    public static func attemptLimit(issue: Int) -> String {
        String(
            localized: "Pipeline.Comment.AttemptLimit",
            defaultValue: """
                #\(issue) did not get past the attempt limit, so I \
                stopped. Reply here to continue, or close the issue.
                """
        )
    }

    public static func stackParentClosed(issue: Int, parent: Int) -> String {
        String(
            localized: "Pipeline.Comment.StackParentClosed",
            defaultValue: """
                #\(issue) is stacked on #\(parent), whose pull request was \
                closed without merging, so I stopped. Reply here to say how \
                it should continue, or close the issue.
                """
        )
    }
}
