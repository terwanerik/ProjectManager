import Foundation

/// One line of the workflow runs table, with its text already formatted.
nonisolated public struct ActionsRunRow: Identifiable, Hashable {
    public let id: Int
    public let workflow: String
    public let role: AgentRole?
    public let reference: String
    public let status: ActionsRunStatus
    public let statusText: String
    public let started: String
    /// Shown instead of a role badge, for runs that have no role (Publish).
    public let roleText: String?

    public init(
        id: Int,
        workflow: String,
        role: AgentRole?,
        reference: String,
        status: ActionsRunStatus,
        statusText: String,
        started: String,
        roleText: String? = nil
    ) {
        self.id = id
        self.workflow = workflow
        self.role = role
        self.reference = reference
        self.status = status
        self.statusText = statusText
        self.started = started
        self.roleText = roleText
    }

    /// `now` is a parameter so previews and snapshots stay stable.
    public init(run: WorkflowRun, now: Date) {
        let status = ActionsRunStatus(
            status: run.status,
            conclusion: run.conclusion
        )
        let reference = run.pullRequestNumber.map {
            "\(run.headBranch) · #\($0)"
        } ?? run.headBranch
        self.init(
            id: run.id,
            workflow: run.workflowName,
            role: run.role,
            reference: reference,
            status: status,
            statusText: Self.text(for: status),
            started: RelativeDateTimeFormatter().localizedString(
                for: run.createdAt,
                relativeTo: now
            ),
            roleText: run.role == nil && ActionsMapping.isPublish(
                ActionsMapping.fileName(of: run.workflowPath)
            )
                ? String(
                    localized: "Actions.Run.PublishRole",
                    defaultValue: "Publish"
                )
                : nil
        )
    }

    private static func text(for status: ActionsRunStatus) -> String {
        switch status {
        case .queued:
            String(localized: "Actions.Run.Queued", defaultValue: "Queued")
        case .running:
            String(localized: "Actions.Run.Running", defaultValue: "Running")
        case .succeeded:
            String(localized: "Actions.Run.Passed", defaultValue: "Passed")
        case .failed:
            String(localized: "Actions.Run.Failed", defaultValue: "Failed")
        case .cancelled:
            String(
                localized: "Actions.Run.Cancelled",
                defaultValue: "Cancelled"
            )
        case .skipped:
            String(localized: "Actions.Run.Skipped", defaultValue: "Skipped")
        }
    }
}
