nonisolated public enum ActionsRunStatus: Sendable, Hashable {
    case queued
    case running
    case succeeded
    case failed
    case cancelled
    case skipped

    public init(
        status: WorkflowRunStatus,
        conclusion: WorkflowConclusion?
    ) {
        switch (status, conclusion) {
        case (.queued, _): self = .queued
        case (.inProgress, _): self = .running
        case (.completed, .success): self = .succeeded
        case (.completed, .failure): self = .failed
        case (.completed, .skipped): self = .skipped
        case (.completed, _): self = .cancelled
        }
    }
}
