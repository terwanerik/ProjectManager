import Foundation

/// All text of the Board screen, owned by the ViewModel for mockability.
public struct BoardText {
    public var searchPrompt = String(
        localized: "Board.Search.Prompt",
        defaultValue: "Search issues"
    )
    public var newIssue = String(
        localized: "Board.NewIssue.Title",
        defaultValue: "New Issue"
    )
    public var addIssue = String(
        localized: "Board.Column.AddIssue",
        defaultValue: "Add issue"
    )
    public var newIssueTitleField = String(
        localized: "Board.NewIssue.TitleField",
        defaultValue: "Title"
    )
    public var newIssueBodyField = String(
        localized: "Board.NewIssue.BodyField",
        defaultValue: "Description"
    )
    public var create = String(
        localized: "Board.NewIssue.Create",
        defaultValue: "Create"
    )
    public var cancel = String(
        localized: "Board.NewIssue.Cancel",
        defaultValue: "Cancel"
    )
    public var refresh = String(
        localized: "Board.Toolbar.Refresh",
        defaultValue: "Refresh"
    )
    public var showClosed = String(
        localized: "Board.Toolbar.ShowClosed",
        defaultValue: "Show Closed"
    )
    public var inspector = String(
        localized: "Board.Toolbar.Inspector",
        defaultValue: "Inspector"
    )
    public var moveToTodo = String(
        localized: "Board.Card.MoveToTodo",
        defaultValue: "Move to Todo"
    )
    public var moveToTop = String(
        localized: "Board.Card.MoveToTop",
        defaultValue: "Move to top"
    )
    public var moveToBottom = String(
        localized: "Board.Card.MoveToBottom",
        defaultValue: "Move to bottom"
    )
    public var close = String(
        localized: "Board.Card.Close",
        defaultValue: "Close"
    )
    public var closeNotPlanned = String(
        localized: "Board.Card.CloseNotPlanned",
        defaultValue: "Close as won't fix"
    )
    public var runTriage = String(
        localized: "Board.Card.RunTriage",
        defaultValue: "Run Triage"
    )
    public var runCode = String(
        localized: "Board.Card.RunCode",
        defaultValue: "Run Code"
    )
    public var pausedRun = String(
        localized: "Board.Error.PausedRun",
        defaultValue: "Resume the repository to run agents."
    )
    public var stopAgent = String(
        localized: "Board.Card.StopAgent",
        defaultValue: "Stop agent"
    )
    public var openOnGitHub = String(
        localized: "Board.Card.OpenOnGitHub",
        defaultValue: "Open on GitHub"
    )
    public var copyLink = String(
        localized: "Board.Card.CopyLink",
        defaultValue: "Copy Link"
    )
    public var errorTitle = String(
        localized: "Board.Error.Title",
        defaultValue: "Something went wrong"
    )
    public var dismiss = String(
        localized: "Board.Error.Dismiss",
        defaultValue: "OK"
    )
    public var refusedDrop = String(
        localized: "Board.Error.RefusedDrop",
        defaultValue: """
            Agents and GitHub move issues into In progress, In review and \
            Done. You can move an issue to Backlog or Todo.
            """
    )
    public var backlogSubtitle = String(
        localized: "Board.Column.BacklogSubtitle",
        defaultValue: "Triage runs on arrival"
    )
    public var todoSubtitle = String(
        localized: "Board.Column.TodoSubtitle",
        defaultValue: "Code picks up from the top"
    )
    public var inReviewSubtitle = String(
        localized: "Board.Column.InReviewSubtitle",
        defaultValue: "Waits for you"
    )
    public var needsYou = String(
        localized: "Board.Card.NeedsYou",
        defaultValue: "Needs your answer"
    )
    public var nextUp = String(
        localized: "Board.Card.NextUp",
        defaultValue: "Next up"
    )
    public var queued = String(
        localized: "Board.Card.Queued",
        defaultValue: "Queued"
    )
    public var filedByYou = String(
        localized: "Board.Card.FiledByYou",
        defaultValue: "Filed by you"
    )
    public var checksPassed = String(
        localized: "Board.Card.ChecksPassed",
        defaultValue: "Checks passed"
    )
    public var mergedByYou = String(
        localized: "Board.Card.MergedByYou",
        defaultValue: "Merged by you"
    )
    public var sendAnswer = String(
        localized: "Board.NeedsYou.SendAnswer",
        defaultValue: "Send answer"
    )
    public var replyOnGitHub = String(
        localized: "Board.NeedsYou.ReplyOnGitHub",
        defaultValue: "Reply on GitHub"
    )
    public var history = String(
        localized: "Board.Inspector.History",
        defaultValue: "History"
    )
    public var unassigned = String(
        localized: "Board.Inspector.Unassigned",
        defaultValue: "Unassigned"
    )
    public var agentsNeverAssign = String(
        localized: "Board.Inspector.AgentsNeverAssign",
        defaultValue: "Agents never assign anyone."
    )
    public var descriptionTitle = String(
        localized: "Board.Inspector.DescriptionTitle",
        defaultValue: "Description"
    )
    public var noDescription = String(
        localized: "Board.Inspector.NoDescription",
        defaultValue: "No description."
    )
    public var commentsTitle = String(
        localized: "Board.Inspector.CommentsTitle",
        defaultValue: "Comments"
    )
    public var noComments = String(
        localized: "Board.Inspector.NoComments",
        defaultValue: "No comments yet."
    )
    public var commentPlaceholder = String(
        localized: "Board.Inspector.CommentPlaceholder",
        defaultValue: "Write a comment"
    )
    public var commentButton = String(
        localized: "Board.Inspector.CommentButton",
        defaultValue: "Comment"
    )
    public var commentFootnote = String(
        localized: "Board.Inspector.CommentFootnote",
        defaultValue: """
            Posted to GitHub as you. Triage reads it and decides what \
            happens next.
            """
    )
    public var commentFailed = String(
        localized: "Board.Inspector.CommentFailed",
        defaultValue: "Couldn't post the comment. Try again."
    )
    public var agentAuthor = String(
        localized: "Board.Inspector.AgentAuthor",
        defaultValue: "Agent"
    )
    public var noSelection = String(
        localized: "Board.Inspector.NoSelection",
        defaultValue: "Select an issue"
    )

    public var loading = String(
        localized: "Board.Loading.Title",
        defaultValue: "Loading issues from GitHub…"
    )

    public func loadFailed(_ message: String) -> String {
        String(
            localized: "Board.Loading.Failed",
            defaultValue: "Couldn't load issues: \(message). Retrying."
        )
    }

    public init() {}
}
