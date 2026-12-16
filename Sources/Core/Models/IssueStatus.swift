import Foundation

nonisolated public enum IssueStatus: String, Sendable, Hashable, Codable,
    CaseIterable
{
    case backlog
    case todo
    case inProgress
    case inReview
    case done
    case notPlanned
    case duplicate

    public static let boardColumns: [IssueStatus] = Array(allCases.prefix(5))

    /// Maps GitHub's status name. Nil, "Draft" and unknown names are Backlog.
    public init(gitHubName: String?) {
        let key = gitHubName?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        self = Self.allCases.first { $0.gitHubName.lowercased() == key }
            ?? .backlog
    }

    public var gitHubName: String {
        switch self {
        case .backlog: "Backlog"
        case .todo: "Todo"
        case .inProgress: "In progress"
        case .inReview: "In review"
        case .done: "Done"
        case .notPlanned: "Not planned"
        case .duplicate: "Duplicate"
        }
    }

    public var isClosed: Bool {
        switch self {
        case .done, .notPlanned, .duplicate: true
        default: false
        }
    }

    public var title: String {
        switch self {
        case .backlog:
            String(localized: "Board.Column.Backlog", defaultValue: "Backlog")
        case .todo:
            String(localized: "Board.Column.Todo", defaultValue: "Todo")
        case .inProgress:
            String(
                localized: "Board.Column.InProgress",
                defaultValue: "In progress"
            )
        case .inReview:
            String(
                localized: "Board.Column.InReview",
                defaultValue: "In review"
            )
        case .done:
            String(localized: "Board.Column.Done", defaultValue: "Done")
        case .notPlanned:
            String(
                localized: "Board.Column.NotPlanned",
                defaultValue: "Not planned"
            )
        case .duplicate:
            String(
                localized: "Board.Column.Duplicate",
                defaultValue: "Duplicate"
            )
        }
    }
}
