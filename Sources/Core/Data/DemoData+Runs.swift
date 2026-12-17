import Foundation

extension DemoData {
    public static func runs() -> [AgentRun] {
        let worktree = { (issue: Int) in
            AppPaths.standard.worktree(for: tabBook.id, issue: issue).path
        }
        return [
            run(1, .triage, 142, .sonnet, .succeeded, start: 240, minutes: 0.6,
                summary: "Added an analysis, marked ready"),
            run(2, .code, 142, .opus, .succeeded, start: 215, minutes: 15,
                summary: "Opened draft pull request #61",
                branch: "issue/142-autoscroll"),
            run(3, .build, 142, .haiku, .failed, start: 185, minutes: 4.2,
                summary: "Run 1284 failed"),
            run(4, .triage, 142, .sonnet, .succeeded, start: 121, minutes: 0.6,
                summary: "Sent build errors to Code"),
            run(5, .code, 142, .opus, .needsInput, start: 20, minutes: 11,
                attempt: 2, summary: "Fixing build errors",
                worktree: worktree(142), branch: "issue/142-autoscroll"),
            run(6, .triage, 138, .sonnet, .succeeded, start: 400, minutes: 0.5,
                summary: "Added an analysis, marked ready"),
            run(7, .code, 138, .opus, .succeeded, start: 380, minutes: 40,
                summary: "Opened draft pull request #58",
                branch: "issue/138-album-art"),
            run(8, .build, 138, .haiku, .succeeded, start: 50, minutes: 4,
                summary: "Run 1283 passed"),
            run(9, .test, 138, .sonnet, .running, start: 6.5, minutes: nil,
                summary: "Watching Actions run 1285",
                worktree: worktree(138), branch: "issue/138-album-art"),
            run(10, .comment, 138, .haiku, .succeeded, start: 90, minutes: 0.4,
                summary: "Answered a review comment"),
            run(11, .code, 147, .opus, .queued, start: 0,
                minutes: nil, summary: "Waits for a free Code slot"),
            run(12, .triage, 152, .sonnet, .running, start: 2, minutes: nil,
                summary: "Reading the issue")
        ]
    }

    public static func logs() -> [UUID: [LogEntry]] {
        let code: [(LogKind, Double, String)] = [
            (.assistant, 122, "Reading the triage analysis for #142 and the "
                + "build errors from run 1284."),
            (.tool, 119, "Read Sources/Core/Services/ScrollClock.swift"),
            (.toolResult, 118, "148 lines"),
            (.tool, 113, "Grep \"ScrollClock(\" Sources"),
            (.toolResult, 112, "4 matches in 3 files"),
            (.error, 94, "ScrollClock.swift:58: error: cannot convert "
                + "'Duration' to 'TimeInterval'"),
            (.tool, 80, "Edit Sources/Core/Services/ScrollClock.swift"),
            (.assistant, 61, "Progress now comes from the audio timeline. "
                + "Updating the two callers."),
            (.tool, 44, "Edit Sources/Features/Player/PlayerViewModel.swift"),
            (.tool, 13, "git commit -S -m \"Drive autoscroll from the audio "
                + "clock\""),
            (.toolResult, 6, "Committed 3 files. Pushing to "
                + "issue/142-autoscroll."),
            (.system, 0, "Waiting for your answer on the tempo format.")
        ]
        let test: [(LogKind, Double, String)] = [
            (.assistant, 390, "Build run 1283 passed. Starting the Test "
                + "workflow."),
            (.tool, 385, "gh workflow run pm-test.yml --ref "
                + "issue/138-album-art"),
            (.toolResult, 380, "Run 1285 queued"),
            (.assistant, 370, "Watching run 1285."),
            (.tool, 200, "gh run view 1285"),
            (.toolResult, 199, "In progress, 4 of 9 jobs done"),
            (.assistant, 120, "Waiting for the remaining jobs."),
            (.tool, 20, "gh run view 1285")
        ]
        return [
            uuid(105): entries(code, endingAt: now),
            uuid(109): entries(test, endingAt: now)
        ]
    }

    private static func run(
        _ number: UInt8,
        _ role: AgentRole,
        _ issue: Int,
        _ model: ModelChoice,
        _ state: RunState,
        start: Double,
        minutes: Double?,
        attempt: Int = 1,
        summary: String,
        worktree: String? = nil,
        branch: String? = nil
    ) -> AgentRun {
        let started = ago(minutes: start)
        return AgentRun(
            id: uuid(number),
            repositoryID: tabBook.id,
            issueNumber: issue,
            role: role,
            model: model,
            state: state,
            sessionID: uuid(100 + number),
            attempt: attempt,
            startedAt: started,
            endedAt: minutes.flatMap {
                state.isActive || state == .needsInput
                    ? nil : started.addingTimeInterval($0 * 60)
            },
            worktreePath: worktree,
            branch: branch,
            summary: summary
        )
    }

    private static func entries(
        _ lines: [(LogKind, Double, String)],
        endingAt end: Date
    ) -> [LogEntry] {
        lines.enumerated().map { index, line in
            LogEntry(
                id: index,
                date: end.addingTimeInterval(-line.1),
                kind: line.0,
                text: line.2
            )
        }
    }
}
