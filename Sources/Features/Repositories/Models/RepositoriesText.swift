import Foundation

/// All text of the Repositories screen, owned by the ViewModel.
public struct RepositoriesText {
    public var title = String(
        localized: "Repositories.Header.Title",
        defaultValue: "Repositories"
    )
    public var openIssues = String(
        localized: "Repositories.Card.OpenIssues",
        defaultValue: "Open issues"
    )
    public var agents = String(
        localized: "Repositories.Card.Agents",
        defaultValue: "Running agents"
    )
    public var questions = String(
        localized: "Repositories.Card.Questions",
        defaultValue: "Questions"
    )
    public var runner = String(
        localized: "Repositories.Card.Runner",
        defaultValue: "Runner"
    )
    public var open = String(
        localized: "Repositories.Card.Open",
        defaultValue: "Open"
    )
    public var removeMenuItem = String(
        localized: "Repositories.Remove.MenuItem",
        defaultValue: "Remove…"
    )
    public var removeConfirm = String(
        localized: "Repositories.Remove.Confirm",
        defaultValue: "Remove"
    )
    public var removeMessage = String(
        localized: "Repositories.Remove.Message",
        defaultValue: """
            The local folder, the agents' worktrees and everything on \
            GitHub stay as they are.
            """
    )
    public var addSection = String(
        localized: "Repositories.Add.Title",
        defaultValue: "Add a repository"
    )
    public var addExplanation = String(
        localized: "Repositories.Add.Explanation",
        defaultValue: """
            Choose a local clone. Project Manager links it to GitHub \
            through its remote, and agents and the Coordinator work only \
            inside it.
            """
    )
    public var chooseFolder = String(
        localized: "Repositories.Add.ChooseFolder",
        defaultValue: "Choose Folder…"
    )
    public var errorTitle = String(
        localized: "Repositories.Error.Title",
        defaultValue: "Something went wrong"
    )
    public var dismiss = String(
        localized: "Repositories.Error.Dismiss",
        defaultValue: "OK"
    )

    public func removeTitle(for repository: Repository) -> String {
        String(
            localized: "Repositories.Remove.Title",
            defaultValue: "Stop tracking \(repository.name)?"
        )
    }

    public init() {}
}
