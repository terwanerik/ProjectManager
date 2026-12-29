import Foundation
import Observation

/// The in-memory store the ViewModels read. GitHub is the truth.
@Observable
@MainActor
public final class Workspace {
    public var account: String?
    public var connection: ConnectionState
    public var repositories: [Repository]
    public var issues: [String: [Issue]]
    public var pullRequests: [String: [PullRequest]]
    public var comments: [String: [Int: [Comment]]]
    public var runs: [AgentRun]
    public var logs: [UUID: [LogEntry]]
    public var settings: AppSettings
    public var settingsProposal: AppSettings?
    public var coordinator: [String: [CoordinatorMessage]]
    public var history: [String: [Int: [HistoryEvent]]]
    public var isPaused: Bool
    /// Repositories whose issues and comments GitHubSync has loaded once.
    public var syncedRepositories: Set<String>
    /// Repository id to the message of its last failed sync.
    public var syncErrors: [String: String]
    /// Saved state that could not be read; shown once. Not persisted.
    public var storageWarning: String?
    /// Runs requested from a card menu, started by the driver. Not persisted.
    public var manualStarts: [ManualStart] = []
    /// Claude usage as last read; nil until known. Not persisted.
    public var usage: ClaudeUsage? = nil

    public init(
        account: String? = nil,
        connection: ConnectionState = .online,
        repositories: [Repository] = [],
        issues: [String: [Issue]] = [:],
        pullRequests: [String: [PullRequest]] = [:],
        comments: [String: [Int: [Comment]]] = [:],
        runs: [AgentRun] = [],
        logs: [UUID: [LogEntry]] = [:],
        settings: AppSettings = .defaults,
        settingsProposal: AppSettings? = nil,
        coordinator: [String: [CoordinatorMessage]] = [:],
        history: [String: [Int: [HistoryEvent]]] = [:],
        isPaused: Bool = false,
        syncedRepositories: Set<String> = [],
        syncErrors: [String: String] = [:]
    ) {
        self.account = account
        self.connection = connection
        self.repositories = repositories
        self.issues = issues
        self.pullRequests = pullRequests
        self.comments = comments
        self.runs = runs
        self.logs = logs
        self.settings = settings
        self.settingsProposal = settingsProposal
        self.coordinator = coordinator
        self.history = history
        self.isPaused = isPaused
        self.syncedRepositories = syncedRepositories
        self.syncErrors = syncErrors
    }

    // MARK: Derived

    /// Todo is the queue: your saved order first, then oldest first.
    /// Others: newest first.
    public func issues(
        in repositoryID: String,
        status: IssueStatus
    ) -> [Issue] {
        let matching = (issues[repositoryID] ?? []).filter {
            $0.status == status
        }
        guard status != .todo else {
            return TodoQueue.ordered(
                matching,
                by: settings(for: repositoryID).queueOrder ?? [],
                stacks: settings(for: repositoryID).stacks ?? []
            )
        }
        return matching.sorted { $0.updatedAt > $1.updatedAt }
    }

    public func progress(for issue: Issue) -> RelayProgress {
        if issue.status == .inReview || issue.status == .done {
            return RelayProgress(
                states: Dictionary(
                    uniqueKeysWithValues: AgentRole.stages.map { ($0, .done) }
                )
            )
        }
        let issueRuns = runs.filter {
            $0.repositoryID == issue.repositoryID
                && $0.issueNumber == issue.number
                && AgentRole.stages.contains($0.role)
        }
        var states: [AgentRole: StageState] = [:]
        for role in AgentRole.stages {
            let latest = issueRuns
                .filter { $0.role == role }
                .max { $0.startedAt < $1.startedAt }
            if let latest {
                states[role] = Self.stageState(of: latest.state)
            } else if role == .build || role == .test {
                states[role] = codeStageMarker(role, issueRuns)
            }
        }
        if issue.isReady && states[.triage] == nil { states[.triage] = .done }
        let isRunning = issueRuns.contains { $0.state == .running }
        if issue.isBlocked && !isRunning {
            let latest = issueRuns.max { $0.startedAt < $1.startedAt }
            states[latest?.role ?? .triage] = .blocked
        }
        return RelayProgress(states: states)
    }

    /// Build and Test run as subagents of Code; Code prints their stage.
    private func codeStageMarker(
        _ role: AgentRole,
        _ issueRuns: [AgentRun]
    ) -> StageState? {
        guard
            let code = issueRuns.filter({ $0.role == .code })
                .max(by: { $0.startedAt < $1.startedAt })
        else { return nil }
        return StageMarker.state(for: role, in: logs[code.sessionID] ?? [])
    }

    public func activeRuns(in repositoryID: String) -> [AgentRun] {
        runs.filter { $0.repositoryID == repositoryID && $0.state.isActive }
    }

    /// Marks an active run as stopped by you; the driver keeps that state
    /// when the process ends. Other runs are left alone.
    public func markStoppedByUser(_ id: UUID, at date: Date) {
        guard
            let index = runs.firstIndex(where: { $0.id == id }),
            runs[index].state.isActive
        else { return }
        runs[index].state = .stopped
        runs[index].stopReason = .user
        runs[index].endedAt = date
    }

    public func isUsageOverrideActive(at date: Date = .now) -> Bool {
        guard let until = settings.usageOverrideUntil else { return false }
        return until > date
    }

    /// Lifts the usage limit until the earliest known reset, or until
    /// usage drops, when no reset date is known.
    public func startUsageOverride(at date: Date = .now) {
        settings.usageOverrideStartPercent = usage?.highestPercent
        settings.usageOverrideUntil = usage?.earliestReset ?? .distantFuture
    }

    public func endUsageOverride() {
        settings.usageOverrideStartPercent = nil
        settings.usageOverrideUntil = nil
    }

    /// True when usage is at or above the limit and you have not
    /// overridden it. Unknown usage never blocks.
    public var isOverUsageLimit: Bool {
        guard let usage, !isUsageOverrideActive() else { return false }
        return usage.highestPercent >= settings.usageLimitPercent
    }

    /// True when the issue is open, `blocked`, and waiting on you: its
    /// newest comment is from an agent, or it has none.
    public func needsYou(_ issue: Issue) -> Bool {
        guard issue.isBlocked, !issue.status.isClosed else { return false }
        let thread = comments[issue.repositoryID]?[issue.number] ?? []
        guard let latest = thread.max(by: { $0.createdAt < $1.createdAt })
        else { return true }
        return latest.isFromAgent
    }

    /// Open issues waiting on you in one repository.
    public func issuesNeedingYou(in repositoryID: String) -> [Issue] {
        (issues[repositoryID] ?? []).filter { needsYou($0) }
    }

    /// Open issues waiting on you, across all repositories.
    public var needsYouCount: Int {
        repositories.reduce(0) { $0 + issuesNeedingYou(in: $1.id).count }
    }

    public func settings(for repositoryID: String) -> RepositorySettings {
        settings.settings(for: repositoryID)
    }

    private static func stageState(of state: RunState) -> StageState {
        switch state {
        case .queued: .pending
        case .running: .running
        case .succeeded: .done
        case .failed, .stopped: .failed
        case .needsInput: .blocked
        }
    }
}
