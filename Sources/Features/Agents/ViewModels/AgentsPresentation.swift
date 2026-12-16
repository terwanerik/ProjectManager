import Foundation

/// Turns runs and log entries into the plain data the views show. Shared by
/// the default and mock ViewModels, so the text lives in one place.
public enum AgentsPresentation {
    private static let recentLimit = 30
    private static let labelWidth = 5

    public static func sections(
        runs: [AgentRun],
        frozenNow: Date?
    ) -> [AgentsSection] {
        func rows(_ states: Set<RunState>) -> [AgentRowModel] {
            runs.filter { states.contains($0.state) }
                .sorted { sortDate($0) > sortDate($1) }
                .map { row($0, frozenNow: frozenNow) }
        }
        let groups: [(String, String, [AgentRowModel])] = [
            (
                "running",
                String(
                    localized: "Agents.Section.Running",
                    defaultValue: "Running"
                ),
                rows([.running])
            ),
            (
                "queued",
                String(
                    localized: "Agents.Section.Queued",
                    defaultValue: "Queued"
                ),
                rows([.queued])
            ),
            (
                "needsInput",
                String(
                    localized: "Agents.Section.NeedsYou",
                    defaultValue: "Needs you"
                ),
                rows([.needsInput])
            ),
            (
                "recent",
                String(
                    localized: "Agents.Section.Recent",
                    defaultValue: "Recent"
                ),
                Array(
                    rows([.succeeded, .failed, .stopped]).prefix(recentLimit)
                )
            )
        ]
        return groups.filter { !$0.2.isEmpty }.map {
            AgentsSection(id: $0.0, title: $0.1, rows: $0.2)
        }
    }

    public static func row(
        _ run: AgentRun,
        frozenNow: Date?
    ) -> AgentRowModel {
        AgentRowModel(
            id: run.id,
            role: run.role,
            state: run.state,
            title: title(of: run),
            summary: run.summary,
            detail: detail(of: run),
            stateLabel: stateLabel(run.state),
            startedAt: run.startedAt,
            endedAt: run.endedAt,
            frozenNow: frozenNow
        )
    }

    public static func line(_ entry: LogEntry) -> LogLineModel {
        LogLineModel(
            id: entry.id,
            time: entry.date?.formatted(
                .dateTime.hour().minute().second()
            ) ?? "",
            label: label(of: entry.kind)
                .padding(toLength: labelWidth, withPad: " ", startingAt: 0),
            text: entry.text,
            kind: entry.kind
        )
    }

    /// Only stopped or failed runs can have a worktree worth discarding.
    public static func canDiscard(_ run: AgentRun) -> Bool {
        run.worktreePath != nil
            && (run.state == .failed || run.state == .stopped)
    }

    // MARK: Text

    private static func sortDate(_ run: AgentRun) -> Date {
        run.endedAt ?? run.startedAt
    }

    private static func title(of run: AgentRun) -> String {
        guard let issue = run.issueNumber else { return run.role.name }
        return "\(run.role.name) · #\(issue)"
    }

    private static func detail(of run: AgentRun) -> String {
        var parts = [run.model.displayName]
        let worktree = run.worktreePath.map {
            URL(filePath: $0).lastPathComponent
        }
        switch run.state {
        case .queued:
            break
        case .running, .needsInput:
            if let worktree {
                parts.append(String(
                    localized: "Agents.Row.Worktree",
                    defaultValue: "worktree \(worktree)"
                ))
            }
        case .succeeded, .failed, .stopped:
            if let ended = run.endedAt {
                parts.append(
                    AgentRowModel.duration(from: run.startedAt, to: ended)
                )
            }
            parts.append(
                worktree == nil
                    ? String(
                        localized: "Agents.Row.CleanedUp",
                        defaultValue: "cleaned up"
                    )
                    : String(
                        localized: "Agents.Row.Kept",
                        defaultValue: "worktree kept"
                    )
            )
        }
        return parts.joined(separator: " · ")
    }

    private static func stateLabel(_ state: RunState) -> String {
        switch state {
        case .queued:
            String(localized: "Agents.State.Queued", defaultValue: "Queued")
        case .running:
            String(localized: "Agents.State.Running", defaultValue: "Running")
        case .succeeded:
            String(
                localized: "Agents.State.Succeeded",
                defaultValue: "Succeeded"
            )
        case .failed:
            String(localized: "Agents.State.Failed", defaultValue: "Failed")
        case .needsInput:
            String(
                localized: "Agents.State.NeedsInput",
                defaultValue: "Needs your answer"
            )
        case .stopped:
            String(localized: "Agents.State.Stopped", defaultValue: "Stopped")
        }
    }

    private static func label(of kind: LogKind) -> String {
        switch kind {
        case .user:
            String(localized: "Agents.Log.Kind.User", defaultValue: "user")
        case .assistant:
            String(localized: "Agents.Log.Kind.Text", defaultValue: "text")
        case .tool:
            String(localized: "Agents.Log.Kind.Tool", defaultValue: "tool")
        case .toolResult:
            String(localized: "Agents.Log.Kind.Result", defaultValue: "ok")
        case .system:
            String(localized: "Agents.Log.Kind.System", defaultValue: "info")
        case .error:
            String(localized: "Agents.Log.Kind.Error", defaultValue: "fail")
        }
    }
}
