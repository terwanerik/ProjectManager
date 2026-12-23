import Foundation

/// The inspector of the selected issue, ready to draw.
nonisolated public struct IssueInspectorContent: Sendable, Hashable {
    public let number: Int
    /// "#142", plus the branch when the issue has one.
    public let ref: String
    public let title: String
    /// Nil when the issue has no description.
    public let body: [MarkdownBlock]?
    public let comments: [IssueCommentContent]
    public let progress: RelayProgress
    public let needs: NeedsYouContent?
    public let history: [HistoryEvent]
    public let assignees: String
    /// The issue this one is stacked on.
    public let stackParent: IssueStackLink?
    /// The issue stacked on this one.
    public let stackChild: IssueStackLink?

    public init(
        number: Int,
        ref: String,
        title: String,
        body: [MarkdownBlock]?,
        comments: [IssueCommentContent],
        progress: RelayProgress,
        needs: NeedsYouContent?,
        history: [HistoryEvent],
        assignees: String,
        stackParent: IssueStackLink? = nil,
        stackChild: IssueStackLink? = nil
    ) {
        self.number = number
        self.ref = ref
        self.title = title
        self.body = body
        self.comments = comments
        self.progress = progress
        self.needs = needs
        self.history = history
        self.assignees = assignees
        self.stackParent = stackParent
        self.stackChild = stackChild
    }
}

/// A link from the inspector to the neighbour in a stack.
nonisolated public struct IssueStackLink: Sendable, Hashable {
    public let number: Int
    /// "Stacked on #12 · Add the login form".
    public let title: String

    public init(number: Int, title: String) {
        self.number = number
        self.title = title
    }
}
