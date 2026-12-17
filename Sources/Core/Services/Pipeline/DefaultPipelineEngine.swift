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
    /// started one, and during the cooldown.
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
    }

    mutating func evaluate() {
        stopTimedOutRuns()
        guard !snapshot.settings.isPaused else { return }
        triageUntriagedIssues()
        startCode()
        for pullRequest in snapshot.pullRequests
        where pullRequest.state == .open {
            if processFeedback(of: pullRequest) { continue }
            evaluate(pullRequest)
        }
        processComments()
        filePublishFailures()
    }

    // MARK: Rule 1

    private mutating func stopTimedOutRuns() {
        let limit = Double(snapshot.settings.timeLimitMinutes * 60)
        for run in runs where run.state.isActive {
            if snapshot.now.timeIntervalSince(run.startedAt) > limit {
                actions.append(.stopRun(run.id))
            }
        }
    }

    // MARK: Rules 2 to 4

    private func isAllowed(_ issue: Issue) -> Bool {
        allowed.contains(issue.author.lowercased())
    }

    private func runs(_ role: AgentRole, for issue: Int) -> [AgentRun] {
        runs.filter { $0.role == role && $0.issueNumber == issue }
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
            guard
                canStart,
                isAllowed(issue),
                !issue.isReady,
                !busy.contains(issue.number),
                runs(.triage, for: issue.number).isEmpty
            else { continue }
            start(.triage, issue: issue.number, task: .triageNew)
        }
    }

    private mutating func startCode() {
        for issue in snapshot.issues where issue.status == .todo {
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
            let attempts = runs(.code, for: issue.number).count
            guard attempts < snapshot.settings.attemptLimit else {
                askAndBlock(
                    issue,
                    id: issue.number,
                    role: .code,
                    prompt: PipelineText.attemptLimit(issue: issue.number)
                )
                continue
            }
            guard canStart else { continue }
            actions.append(.setStatus(issue: issue.number, .inProgress))
            start(.code, issue: issue.number, task: .code(brief: nil))
            return
        }
    }

    private mutating func askAndBlock(
        _ issue: Issue,
        id: Int,
        role: AgentRole,
        prompt: String,
        kind: QuestionKind = .answer,
        options: [String] = []
    ) {
        actions.append(
            .askUser(
                Question(
                    id: id,
                    repositoryID: snapshot.repository.id,
                    issueNumber: issue.number,
                    role: role,
                    prompt: prompt,
                    options: options,
                    kind: kind
                )
            )
        )
        actions.append(.addLabel(issue: issue.number, IssueLabel.blocked))
    }

    // MARK: Rules 5 to 7

    private func workflowRuns(
        _ role: AgentRole,
        for pullRequest: PullRequest
    ) -> [WorkflowRun] {
        snapshot.workflowRuns.filter {
            $0.repositoryID == snapshot.repository.id
                && $0.role == role
                && $0.headSHA == pullRequest.headSHA
                && ($0.pullRequestNumber ?? pullRequest.number)
                    == pullRequest.number
        }
    }

    private func succeeded(_ runs: [WorkflowRun]) -> Bool {
        runs.contains { $0.status == .completed && $0.conclusion == .success }
    }

    private mutating func evaluate(_ pullRequest: PullRequest) {
        guard
            pullRequest.isDraft,
            let number = pullRequest.issueNumber,
            let issue = snapshot.issues.first(where: { $0.number == number })
        else { return }
        let builds = workflowRuns(.build, for: pullRequest)
        let tests = workflowRuns(.test, for: pullRequest)
        if succeeded(builds) && succeeded(tests) {
            actions.append(.setReadyForReview(pullRequest: pullRequest.number))
            return
        }
        let failed = (builds + tests)
            .filter { $0.status == .completed && $0.conclusion == .failure }
            .max { $0.createdAt < $1.createdAt }
        if let failed {
            handleFailure(failed, issue: issue)
            return
        }
        guard !busy.contains(number) else { return }
        if builds.isEmpty && pullRequest.checks == .none {
            dispatchBuild(for: pullRequest, issue: issue)
        } else if succeeded(builds) && tests.isEmpty {
            actions.append(
                .dispatchWorkflow(.test, pullRequest: pullRequest.number)
            )
        }
    }

    private mutating func dispatchBuild(
        for pullRequest: PullRequest,
        issue: Issue
    ) {
        let settings = snapshot.settings
        let needsApproval = WorkflowApproval.isRequired(
            pullRequest,
            settings: settings
        )
        guard !WorkflowApproval.isDispatchAllowed(
            pullRequest,
            settings: settings
        ) else {
            // Approving does not clear the label, so do it here.
            if needsApproval && issue.isBlocked {
                actions.append(
                    .removeLabel(issue: issue.number, IssueLabel.blocked)
                )
            }
            actions.append(
                .dispatchWorkflow(.build, pullRequest: pullRequest.number)
            )
            return
        }
        guard !issue.isBlocked else { return }
        askAndBlock(
            issue,
            id: pullRequest.number,
            role: .build,
            prompt: PipelineText.approval(pullRequest: pullRequest.number),
            kind: .approval(
                prNumber: pullRequest.number,
                sha: pullRequest.headSHA
            ),
            options: PipelineText.approvalOptions
        )
    }

    private mutating func handleFailure(_ failed: WorkflowRun, issue: Issue) {
        guard !issue.isBlocked, !busy.contains(issue.number) else { return }
        let handled = runs(.code, for: issue.number).contains {
            $0.startedAt >= failed.createdAt
        }
        guard !handled else { return }
        if runs(.code, for: issue.number).count
            < snapshot.settings.attemptLimit
        {
            guard canStart else { return }
            start(
                .code,
                issue: issue.number,
                task: .fixFailure(workflowRunID: failed.id)
            )
        } else {
            askAndBlock(
                issue,
                id: failed.id,
                role: .triage,
                prompt: PipelineText.attemptLimit(issue: issue.number)
            )
        }
    }

    // MARK: Publish

    private mutating func filePublishFailures() {
        guard snapshot.settings.autoPublish else { return }
        for run in snapshot.workflowRuns
        where run.repositoryID == snapshot.repository.id
            && ActionsMapping.isPublish(
                ActionsMapping.fileName(of: run.workflowPath)
            )
            && run.status == .completed
            && run.conclusion == .failure
            // shortcut: run ids share the processed-id set with comment
            // ids; a collision is unlikely, split the set if one shows up.
            && !snapshot.processedCommentIDs.contains(run.id)
        {
            actions.append(
                .fileIssue(
                    title: PipelineText.publishFailedTitle(
                        sha: String(run.headSHA.prefix(7))
                    ),
                    body: PipelineText.publishFailedBody(url: run.url),
                    sourceRunID: run.id
                )
            )
            actions.append(.markProcessed(commentID: run.id))
        }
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
            isAllowed(issue)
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
            !busy.contains(number),
            !issue.isBlocked
        else { return false }
        guard canStart else { return true }
        if !pullRequest.isDraft {
            actions.append(.convertToDraft(pullRequest: pullRequest.number))
        }
        if issue.status != .inProgress {
            actions.append(.setStatus(issue: number, .inProgress))
        }
        let ids = remaining.map(\.id)
        start(
            .code,
            issue: number,
            task: .prFeedback(pullRequest: pullRequest.number, commentIDs: ids)
        )
        actions.append(contentsOf: ids.map { .markProcessed(commentID: $0) })
        return true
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
                } else if canStart && !busy.contains(issue.number) {
                    start(
                        .triage,
                        issue: issue.number,
                        task: .triageComment(commentID: comment.id)
                    )
                    actions.append(.markProcessed(commentID: comment.id))
                }
            }
        }
    }
}

nonisolated public enum PipelineText {
    public static let approvalOptions = [
        String(localized: "Pipeline.Question.Approve", defaultValue: "Approve"),
        String(localized: "Pipeline.Question.Reject", defaultValue: "Reject")
    ]

    public static func approval(pullRequest: Int) -> String {
        String(
            localized: "Pipeline.Question.Approval",
            defaultValue: """
                Pull request #\(pullRequest) changes workflow or build \
                scripts. Run the build anyway?
                """
        )
    }

    public static func attemptLimit(issue: Int) -> String {
        String(
            localized: "Pipeline.Question.AttemptLimit",
            defaultValue: """
                #\(issue) did not get past the attempt limit. How should \
                it continue?
                """
        )
    }
}

nonisolated extension PipelineText {
    public static func publishFailedTitle(sha: String) -> String {
        String(
            localized: "Pipeline.Publish.FailedTitle",
            defaultValue: "Publish failed on \(sha)"
        )
    }

    public static func publishFailedBody(url: URL) -> String {
        String(
            localized: "Pipeline.Publish.FailedBody",
            defaultValue: "\(url.absoluteString)\n\nFiled by Publish."
        )
    }

    public static func fixFailureComment(
        role: String,
        url: URL,
        log: String
    ) -> String {
        String(
            localized: "Pipeline.Failure.Comment",
            defaultValue: """
                \(role) failed: \(url.absoluteString)

                ```
                \(log)
                ```

                The Code agent is fixing it.
                """
        )
    }
}
