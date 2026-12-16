import Foundation

/// The inspector of the selected issue, ready to draw.
nonisolated public struct IssueInspectorContent: Sendable, Hashable {
    public let number: Int
    /// "#142", plus the branch when the issue has one.
    public let ref: String
    public let title: String
    public let progress: RelayProgress
    public let needs: NeedsYouContent?
    public let history: [HistoryEvent]
    public let assignees: String

    public init(
        number: Int,
        ref: String,
        title: String,
        progress: RelayProgress,
        needs: NeedsYouContent?,
        history: [HistoryEvent],
        assignees: String
    ) {
        self.number = number
        self.ref = ref
        self.title = title
        self.progress = progress
        self.needs = needs
        self.history = history
        self.assignees = assignees
    }
}
