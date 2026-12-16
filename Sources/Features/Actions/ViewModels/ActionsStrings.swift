import Foundation

/// Text shared by the real and the mock ViewModel.
@MainActor
public enum ActionsStrings {
    public static let title = String(
        localized: "Actions.Title",
        defaultValue: "Actions"
    )
    public static let runsHeader = String(
        localized: "Actions.Runs.Header",
        defaultValue: "Workflow runs"
    )
    public static let emptyRunsTitle = String(
        localized: "Actions.Runs.Empty",
        defaultValue: "No workflow runs yet"
    )
    public static let workflowColumn = String(
        localized: "Actions.Column.Workflow",
        defaultValue: "Workflow"
    )
    public static let roleColumn = String(
        localized: "Actions.Column.Role",
        defaultValue: "Role"
    )
    public static let referenceColumn = String(
        localized: "Actions.Column.Reference",
        defaultValue: "Branch"
    )
    public static let statusColumn = String(
        localized: "Actions.Column.Status",
        defaultValue: "Status"
    )
    public static let startedColumn = String(
        localized: "Actions.Column.Started",
        defaultValue: "Started"
    )
    public static let runnerHeader = String(
        localized: "Actions.Runner.Header",
        defaultValue: "Runner"
    )
    public static let runnerLabel = String(
        localized: "Actions.Runner.Label",
        defaultValue: "This Mac"
    )
    public static let installTitle = String(
        localized: "Actions.Runner.Install",
        defaultValue: "Install"
    )
    public static let startTitle = String(
        localized: "Actions.Runner.Start",
        defaultValue: "Start"
    )
    public static let restartTitle = String(
        localized: "Actions.Runner.Restart",
        defaultValue: "Restart"
    )
    public static let optionsHeader = String(
        localized: "Actions.Options.Header",
        defaultValue: "Options"
    )
    public static let autoPublishTitle = String(
        localized: "Actions.Options.AutoPublish",
        defaultValue: "Run Publish automatically"
    )
    public static let requireApprovalTitle = String(
        localized: "Actions.Options.RequireApproval",
        defaultValue: "Changes to workflows wait for approval"
    )
    public static let workflowsHeader = String(
        localized: "Actions.Workflows.Header",
        defaultValue: "Workflow files"
    )
    public static let managedLabel = String(
        localized: "Actions.Workflows.Managed",
        defaultValue: "Managed"
    )

    public static func subtitle(workflows: Int) -> String {
        String(
            localized: "Actions.Subtitle",
            defaultValue: "\(workflows) workflows"
        )
    }

    public static func text(for state: RunnerState) -> String {
        switch state {
        case .notInstalled:
            String(
                localized: "Actions.Runner.NotInstalled",
                defaultValue: "Not installed"
            )
        case .offline:
            String(
                localized: "Actions.Runner.Offline",
                defaultValue: "Offline"
            )
        case .idle:
            String(
                localized: "Actions.Runner.Idle",
                defaultValue: "Online, waiting for jobs"
            )
        case .busy(let job):
            String(
                localized: "Actions.Runner.Busy",
                defaultValue: "Running \(job)"
            )
        case .failed(let message):
            String(
                localized: "Actions.Runner.Failed",
                defaultValue: "Failed: \(message)"
            )
        }
    }
}
