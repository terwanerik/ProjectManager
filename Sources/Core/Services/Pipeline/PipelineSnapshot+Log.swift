import Foundation

nonisolated extension PipelineSnapshot {
    /// A multi-line description for logs; never includes any text bodies.
    public var logDescription: String {
        let users = allowedUsers.sorted().joined(separator: ", ")
        var lines = [
            "repo=\(repository.id) paused=\(settings.isPaused) "
                + "attemptLimit=\(settings.attemptLimit) "
                + "cooldown=\(Int(cooldown))s "
                + "usageBlocked=\(usageBlocked) allowed=[\(users)] "
                + "processed=\(processedCommentIDs.count) "
                + "issues=\(issues.count) prs=\(pullRequests.count) "
                + "runs=\(runs.count)"
        ]
        for issue in issues {
            let list = comments[issue.number] ?? []
            let unprocessed = list.filter {
                !processedCommentIDs.contains($0.id)
            }.count
            lines.append(
                "  #\(issue.number) "
                    + "status=\(String(describing: issue.status)) "
                    + "labels=[\(issue.labels.joined(separator: ", "))] "
                    + "author=\(issue.author) comments=\(list.count) "
                    + "unprocessed=\(unprocessed) "
                    + "pr=\(issue.pullRequestNumber.map(String.init) ?? "none")"
            )
        }
        for pr in pullRequests {
            let unprocessed = pr.feedback.filter {
                !processedCommentIDs.contains($0.id)
            }.count
            lines.append(
                "  PR #\(pr.number) "
                    + "issue=\(pr.issueNumber.map { "#\($0)" } ?? "none") "
                    + "state=\(String(describing: pr.state)) "
                    + "head=\(pr.headBranch) fork=\(pr.isFromFork) "
                    + "mergeable=\(String(describing: pr.mergeable)) "
                    + "feedback=\(pr.feedback.count) "
                    + "unprocessedFeedback=\(unprocessed)"
            )
        }
        for run in runs {
            let issue = run.issueNumber.map { "#\($0)" } ?? "none"
            let stop = run.stopReason.map { String(describing: $0) } ?? "none"
            let task = run.task?.logDescription ?? "none"
            lines.append(
                "  run \(run.id.uuidString) issue=\(issue) "
                    + "role=\(String(describing: run.role)) "
                    + "state=\(String(describing: run.state)) stop=\(stop) "
                    + "attempt=\(run.attempt) task=\(task) "
                    + "started=\(run.startedAt.ISO8601Format()) "
                    + "resumed=\(run.resumedAt?.ISO8601Format() ?? "none") "
                    + "ended=\(run.endedAt?.ISO8601Format() ?? "none") "
                    + "session=\(run.sessionID.uuidString)"
            )
        }
        return lines.joined(separator: "\n")
    }
}
