import Foundation

/// The workflow approval gate, shared by the engine and the driver.
nonisolated public enum WorkflowApproval {
    /// The pull request touches files that run code and approval is on.
    public static func isRequired(
        _ pullRequest: PullRequest,
        settings: RepositorySettings
    ) -> Bool {
        settings.requireWorkflowApproval
            && WorkflowChangeGuard.requiresApproval(pullRequest.changedFiles)
    }

    public static func isDispatchAllowed(
        _ pullRequest: PullRequest,
        settings: RepositorySettings
    ) -> Bool {
        let key = "\(pullRequest.number)@\(pullRequest.headSHA)"
        return !isRequired(pullRequest, settings: settings)
            || settings.approvedChanges.contains(key)
    }
}
