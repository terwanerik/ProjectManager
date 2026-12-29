import AppKit
import Foundation
import Observation
import OSLog

@MainActor
public protocol MenuBarViewModel: AnyObject, Observable {
    var runRows: [MenuBarRow] { get }
    var blockedRows: [MenuBarRow] { get }
    var emptyText: String { get }
    var pauseTitle: String { get }
    var openTitle: String { get }
    var quitTitle: String { get }
    var attentionLabel: String { get }
    /// The highest usage percent as 0 to 1; nil until usage is known.
    var usageFraction: Double? { get }
    var limitFraction: Double { get }
    var isOverLimit: Bool { get }
    var usageTitle: String { get }
    var usageRows: [UsageRow] { get }
    /// Set while new runs wait for usage; empty otherwise.
    var pausedText: String { get }
    var overrideTitle: String { get }
    var isOverrideActive: Bool { get }
    func togglePause()
    func quit()
    func toggleOverride()
}

@Observable
public final class DefaultMenuBarViewModel: MenuBarViewModel {
    private let workspace: Workspace
    private let settingsStore: (any SettingsStore)?
    private let terminate: @MainActor () -> Void
    private let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "App",
        category: "MenuBar"
    )

    /// `terminate` runs the app's quit path, which waits for `shutDown()`.
    public init(
        workspace: Workspace,
        settingsStore: (any SettingsStore)? = nil,
        terminate: @escaping @MainActor () -> Void = {
            NSApplication.shared.terminate(nil)
        }
    ) {
        self.workspace = workspace
        self.settingsStore = settingsStore
        self.terminate = terminate
    }

    public var runRows: [MenuBarRow] {
        workspace.runs.filter(\.state.isActive).map { run in
            MenuBarRow(
                id: run.id.uuidString,
                role: run.role,
                isRunning: run.state == .running,
                heading: heading(run.role, run.issueNumber),
                detail: "\(repositoryName(run.repositoryID)) · \(run.summary)",
                caption: run.model.displayName,
                startedAt: run.startedAt,
                isBlocked: false,
                repositoryID: run.repositoryID
            )
        }
    }

    public var blockedRows: [MenuBarRow] {
        workspace.repositories.flatMap { repository in
            workspace.issuesNeedingYou(in: repository.id).map { issue in
                MenuBarRow(
                    id: "blocked-\(repository.id)-\(issue.number)",
                    role: blockedRole(issue, in: repository.id),
                    isRunning: false,
                    heading: "#\(issue.number) · \(issue.title)",
                    detail: String(
                        localized: "MenuBar.Blocked.Detail",
                        defaultValue: "Blocked, waiting for you"
                    ),
                    caption: repository.name,
                    startedAt: nil,
                    isBlocked: true,
                    repositoryID: repository.id
                )
            }
        }
    }

    public var emptyText: String {
        String(
            localized: "MenuBar.Empty",
            defaultValue: "No agents running"
        )
    }

    public var pauseTitle: String {
        workspace.isPaused
            ? String(
                localized: "MenuBar.ResumeAll",
                defaultValue: "Resume all"
            )
            : String(localized: "MenuBar.PauseAll", defaultValue: "Pause all")
    }

    public var openTitle: String {
        String(
            localized: "MenuBar.Open",
            defaultValue: "Open Project Manager"
        )
    }

    public var quitTitle: String {
        String(
            localized: "MenuBar.Quit",
            defaultValue: "Quit Project Manager"
        )
    }

    public var attentionLabel: String {
        String(
            localized: "MenuBar.Attention",
            defaultValue: "Needs your answer"
        )
    }

    public func togglePause() {
        workspace.isPaused.toggle()
    }

    public func quit() {
        terminate()
    }

    public var usageFraction: Double? {
        workspace.usage.map { Double($0.highestPercent) / 100 }
    }

    public var limitFraction: Double {
        Double(workspace.settings.usageLimitPercent) / 100
    }

    public var isOverLimit: Bool { workspace.isOverUsageLimit }

    public var usageTitle: String {
        String(localized: "MenuBar.Usage.Title", defaultValue: "Claude usage")
    }

    public var usageRows: [UsageRow] {
        guard let usage = workspace.usage else { return [] }
        var rows = [
            usageRow(
                id: "session",
                title: String(
                    localized: "MenuBar.Usage.Session",
                    defaultValue: "Session"
                ),
                window: usage.session
            )
        ]
        if let week = usage.week {
            rows.append(
                usageRow(
                    id: "week",
                    title: String(
                        localized: "MenuBar.Usage.Week",
                        defaultValue: "Week"
                    ),
                    window: week
                )
            )
        }
        return rows
    }

    public var pausedText: String {
        guard workspace.isOverUsageLimit else { return "" }
        return String(
            localized: "MenuBar.Usage.Paused",
            defaultValue: "New runs wait for your usage to reset"
        )
    }

    public var overrideTitle: String {
        isOverrideActive
            ? String(
                localized: "MenuBar.Usage.StopOverride",
                defaultValue: "Stop override"
            )
            : String(
                localized: "MenuBar.Usage.Override",
                defaultValue: "Use 100% until reset"
            )
    }

    public var isOverrideActive: Bool {
        workspace.isUsageOverrideActive()
    }

    public func toggleOverride() {
        if isOverrideActive {
            workspace.endUsageOverride()
        } else {
            workspace.startUsageOverride()
        }
        guard let settingsStore else { return }
        let settings = workspace.settings
        Task {
            do {
                try await settingsStore.save(settings)
            } catch {
                logger.error(
                    "Saving the override failed: \(error.localizedDescription)"
                )
            }
        }
    }

    private func usageRow(
        id: String,
        title: String,
        window: UsageWindow
    ) -> UsageRow {
        let percentText = (Double(window.percent) / 100).formatted(.percent)
        return UsageRow(
            id: id,
            title: title,
            value: String(
                localized: "MenuBar.Usage.Used",
                defaultValue: "\(percentText) used"
            ),
            detail: window.resetsAt.map(resetText) ?? "",
            fraction: min(max(Double(window.percent) / 100, 0), 1)
        )
    }

    private func resetText(_ date: Date) -> String {
        let time = Calendar.current.isDateInToday(date)
            ? date.formatted(date: .omitted, time: .shortened)
            : date.formatted(date: .abbreviated, time: .shortened)
        return String(
            localized: "MenuBar.Usage.Resets",
            defaultValue: "Resets \(time)"
        )
    }

    private func heading(_ role: AgentRole, _ issue: Int?) -> String {
        guard let issue else { return role.name }
        return "\(role.name) · #\(issue)"
    }

    /// The role of the issue's latest run, triage when it never ran.
    private func blockedRole(
        _ issue: Issue,
        in repositoryID: String
    ) -> AgentRole {
        workspace.runs
            .filter {
                $0.repositoryID == repositoryID
                    && $0.issueNumber == issue.number
            }
            .max { $0.startedAt < $1.startedAt }?.role ?? .triage
    }

    private func repositoryName(_ id: String) -> String {
        workspace.repositories.first { $0.id == id }?.name ?? id
    }
}

@Observable
public final class MockMenuBarViewModel: MenuBarViewModel {
    public var runRows: [MenuBarRow]
    public var blockedRows: [MenuBarRow]
    public let emptyText = "No agents running"
    public var pauseTitle = "Pause all"
    public let openTitle = "Open Project Manager"
    public let quitTitle = "Quit Project Manager"
    public let attentionLabel = "Needs your answer"
    public private(set) var pauseCount = 0
    public private(set) var quitCount = 0
    public var usageFraction: Double?
    public var limitFraction = 0.8
    public var isOverLimit = false
    public let usageTitle = "Claude usage"
    public var usageRows: [UsageRow]
    public var pausedText: String
    public var overrideTitle = "Use 100% until reset"
    public var isOverrideActive = false
    public private(set) var overrideToggleCount = 0

    public init(
        runRows: [MenuBarRow] = [],
        blockedRows: [MenuBarRow] = [],
        usageFraction: Double? = nil,
        usageRows: [UsageRow] = [],
        isOverLimit: Bool = false,
        isOverrideActive: Bool = false
    ) {
        self.runRows = runRows
        self.blockedRows = blockedRows
        self.usageFraction = usageFraction
        self.usageRows = usageRows
        self.isOverLimit = isOverLimit
        self.isOverrideActive = isOverrideActive
        pausedText = isOverLimit && !isOverrideActive
            ? "New runs wait for your usage to reset"
            : ""
        overrideTitle = isOverrideActive
            ? "Stop override"
            : "Use 100% until reset"
    }

    public func togglePause() { pauseCount += 1 }

    public func quit() { quitCount += 1 }
    public func toggleOverride() { overrideToggleCount += 1 }
}
