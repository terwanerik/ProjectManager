import AppKit
import Foundation
import Observation

@MainActor
public protocol MenuBarViewModel: AnyObject, Observable {
    var runRows: [MenuBarRow] { get }
    var questionRows: [MenuBarRow] { get }
    var emptyText: String { get }
    var pauseTitle: String { get }
    var openTitle: String { get }
    var quitTitle: String { get }
    var attentionLabel: String { get }
    func togglePause()
    func quit()
}

@Observable
public final class DefaultMenuBarViewModel: MenuBarViewModel {
    private let workspace: Workspace
    private let terminate: @MainActor () -> Void

    /// `terminate` runs the app's quit path, which waits for `shutDown()`.
    public init(
        workspace: Workspace,
        terminate: @escaping @MainActor () -> Void = {
            NSApplication.shared.terminate(nil)
        }
    ) {
        self.workspace = workspace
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
                isQuestion: false,
                repositoryID: run.repositoryID
            )
        }
    }

    public var questionRows: [MenuBarRow] {
        workspace.questions.map { question in
            MenuBarRow(
                id: "question-\(question.repositoryID)-\(question.id)",
                role: question.role,
                isRunning: false,
                heading: heading(question.role, question.issueNumber),
                detail: String(
                    localized: "MenuBar.Question.Detail",
                    defaultValue: "Has a question for you"
                ),
                caption: repositoryName(question.repositoryID),
                startedAt: nil,
                isQuestion: true,
                repositoryID: question.repositoryID
            )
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

    private func heading(_ role: AgentRole, _ issue: Int?) -> String {
        guard let issue else { return role.name }
        return "\(role.name) · #\(issue)"
    }

    private func repositoryName(_ id: String) -> String {
        workspace.repositories.first { $0.id == id }?.name ?? id
    }
}

@Observable
public final class MockMenuBarViewModel: MenuBarViewModel {
    public var runRows: [MenuBarRow]
    public var questionRows: [MenuBarRow]
    public let emptyText = "No agents running"
    public var pauseTitle = "Pause all"
    public let openTitle = "Open Project Manager"
    public let quitTitle = "Quit Project Manager"
    public let attentionLabel = "Needs your answer"
    public private(set) var pauseCount = 0
    public private(set) var quitCount = 0

    public init(
        runRows: [MenuBarRow] = [],
        questionRows: [MenuBarRow] = []
    ) {
        self.runRows = runRows
        self.questionRows = questionRows
    }

    public func togglePause() { pauseCount += 1 }

    public func quit() { quitCount += 1 }
}
