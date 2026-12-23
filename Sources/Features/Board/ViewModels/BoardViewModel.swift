import AppKit
import Foundation
import Observation
import OSLog

@MainActor
public protocol BoardViewModel: AnyObject, Observable {
    var text: BoardText { get }
    var searchText: String { get set }
    var showsClosed: Bool { get set }
    var selectedIssueNumber: Int? { get set }
    var isInspectorPresented: Bool { get set }
    var isNewIssuePresented: Bool { get set }
    var draftTitle: String { get set }
    var draftBody: String { get set }
    var answerSelection: String? { get set }
    var commentDraft: String { get set }
    var errorMessage: String? { get set }
    /// The column a card is being dragged over.
    var dropTarget: IssueStatus? { get set }
    /// Todo cards picked for a group action.
    var checkedIssues: Set<Int> { get set }
    var isNewGroupPresented: Bool { get set }
    var groupNameDraft: String { get set }

    var columns: [BoardColumnContent] { get }
    var inspector: IssueInspectorContent? { get }
    var canCreateIssue: Bool { get }
    var isPostingComment: Bool { get }
    var canPostComment: Bool { get }
    /// The groups of this repository, for the "Add to group" menu.
    var groups: [BoardGroupContent] { get }
    var canCreateGroup: Bool { get }
    /// True until the repository has synced or shows its first issues.
    var isLoading: Bool { get }
    /// The last sync failure, formatted for display.
    var loadError: String? { get }
    /// True while a manual refresh runs.
    var isRefreshing: Bool { get }

    func refresh() async
    func select(_ number: Int)
    /// Clears the selection and closes the inspector.
    func deselect()
    func beginNewIssue(in status: IssueStatus)
    func submitNewIssue() async
    func dragItem(for number: Int) -> IssueDragItem
    /// True when the drop is accepted; refused drops set `errorMessage`.
    /// Dropping on a Todo card (`target`) places the items before it.
    func drop(
        _ items: [IssueDragItem],
        on status: IssueStatus,
        before target: Int?
    ) -> Bool
    func moveToTodo(_ number: Int)
    /// Places a Todo issue before `target`, or last when nil.
    func moveInQueue(_ number: Int, before target: Int?)
    func close(_ number: Int, reason: IssueCloseReason) async
    func canStopAgent(on number: Int) -> Bool
    func stopAgent(on number: Int) async
    /// Queues a Triage or Code run; refused while paused.
    func run(_ role: AgentRole, on number: Int)
    /// True for an open issue without an active run.
    func canRun(on number: Int) -> Bool
    func sendAnswer() async
    func postComment() async
    func url(for number: Int) -> URL?
    func copyLink(of number: Int)

    func toggleChecked(_ number: Int)
    /// Opens the name sheet for a new group of the card, or of all
    /// checked cards when it is one of them.
    func beginNewGroup(for number: Int)
    func submitNewGroup() async
    /// Appends the card, or all checked cards when it is one of them,
    /// to the group in queue order.
    func addToGroup(_ id: UUID, issue number: Int) async
    func isInGroup(_ number: Int) -> Bool
    /// Removes the issue and everything stacked above it.
    func removeFromGroup(_ number: Int) async
    func deleteGroup(_ id: UUID) async
}

@Observable
public final class DefaultBoardViewModel: BoardViewModel {
    public let text = BoardText()
    public var searchText = ""
    public var showsClosed = false
    public var selectedIssueNumber: Int?
    public var isInspectorPresented = false
    public var isNewIssuePresented = false
    public var draftTitle = ""
    public var draftBody = ""
    public var answerSelection: String?
    public var commentDraft = ""
    public var errorMessage: String?
    public var dropTarget: IssueStatus?
    public var checkedIssues: Set<Int> = []
    public var isNewGroupPresented = false
    public var groupNameDraft = ""
    public private(set) var isPostingComment = false
    public private(set) var isRefreshing = false

    /// Only you move issues here; agents and GitHub own the other columns.
    private static let userStatuses: Set<IssueStatus> = [.backlog, .todo]
    private static let closedStatuses: Set<IssueStatus> = [
        .done, .notPlanned, .duplicate
    ]

    private let workspace: Workspace
    private let repository: Repository
    private let github: any GitHubService
    private let settingsStore: any SettingsStore
    private let sync: any IssueSyncService
    private let runner: any AgentRunner
    private let wake: (String) -> Void
    private let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "App",
        category: "BoardViewModel"
    )
    private var draftStatus = IssueStatus.backlog
    /// The issues the new group will start with.
    private var groupDraftIssues: [Int] = []
    /// GitHub label names stop at 50 characters.
    private static let maximumGroupNameLength =
        50 - IssueStack.labelPrefix.count
    @ObservationIgnored private var markdownCache: [String: [MarkdownBlock]]
        = [:]

    public init(
        workspace: Workspace,
        repository: Repository,
        github: any GitHubService,
        settingsStore: any SettingsStore,
        sync: any IssueSyncService,
        runner: any AgentRunner,
        wake: @escaping (String) -> Void = { _ in }
    ) {
        self.workspace = workspace
        self.repository = repository
        self.github = github
        self.settingsStore = settingsStore
        self.sync = sync
        self.runner = runner
        self.wake = wake
    }

    // MARK: Board

    public var columns: [BoardColumnContent] {
        let closed: [IssueStatus] = showsClosed ? [.notPlanned, .duplicate] : []
        return (IssueStatus.boardColumns + closed).map { status in
            let all = workspace.issues(in: repository.id, status: status)
            var headed = Set<UUID>()
            let cards = all.enumerated()
                .filter { matchesSearch($0.element) }
                .map {
                    card(
                        for: $0.element,
                        queueIndex: $0.offset,
                        showsHeader: status == .todo,
                        headed: &headed
                    )
                }
            return BoardColumnContent(
                status: status,
                title: status.title,
                subtitle: subtitle(for: status),
                count: cards.count,
                cards: cards,
                showsAdd: Self.userStatuses.contains(status)
            )
        }
    }

    public var isLoading: Bool {
        !workspace.syncedRepositories.contains(repository.id)
            && (workspace.issues[repository.id] ?? []).isEmpty
    }

    public var loadError: String? {
        workspace.syncErrors[repository.id].map { text.loadFailed($0) }
    }

    public var canCreateIssue: Bool {
        !draftTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public func refresh() async {
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }
        await sync.refresh(repository, force: true)
    }

    public func select(_ number: Int) {
        if selectedIssueNumber != number {
            answerSelection = nil
            commentDraft = ""
        }
        selectedIssueNumber = number
        isInspectorPresented = true
    }

    public func deselect() {
        selectedIssueNumber = nil
        isInspectorPresented = false
        answerSelection = nil
        commentDraft = ""
    }

    public func dragItem(for number: Int) -> IssueDragItem {
        IssueDragItem(repositoryID: repository.id, number: number)
    }

    public func drop(
        _ items: [IssueDragItem],
        on status: IssueStatus,
        before target: Int? = nil
    ) -> Bool {
        let numbers = items.filter { $0.repositoryID == repository.id }
            .map(\.number)
        guard !numbers.isEmpty else { return false }
        guard Self.userStatuses.contains(status) else {
            errorMessage = text.refusedDrop
            return false
        }
        Task {
            for number in numbers {
                if status == .todo, let target {
                    guard number != target else { continue }
                    if issue(number)?.status != .todo {
                        await move(number, to: .todo)
                    }
                    moveInQueue(number, before: target)
                } else {
                    await move(number, to: status)
                }
            }
        }
        return true
    }

    public func moveInQueue(_ number: Int, before target: Int?) {
        if let stack = IssueStack.stack(containing: number, in: stacks),
            isStarted(stack)
        {
            errorMessage = text.stackStarted
            return
        }
        var order = workspace.issues(in: repository.id, status: .todo)
            .map(\.number)
        order.removeAll { $0 == number }
        if let target, let index = order.firstIndex(of: target) {
            order.insert(number, at: index)
        } else {
            order.append(number)
        }
        saveSettings { $0.queueOrder = order }
    }

    /// Applies the change to this repository's settings and saves them.
    private func saveSettings(
        _ change: (inout RepositorySettings) -> Void
    ) {
        var all = workspace.settings
        var repositorySettings = all.settings(for: repository.id)
        change(&repositorySettings)
        if let index = all.repositories.firstIndex(
            where: { $0.repositoryID == repository.id }
        ) {
            all.repositories[index] = repositorySettings
        } else {
            all.repositories.append(repositorySettings)
        }
        workspace.settings = all
        Task {
            do {
                try await settingsStore.save(all)
            } catch {
                logger.error(
                    "Settings save failed: \(error.localizedDescription)"
                )
                errorMessage = error.localizedDescription
            }
        }
    }

    /// Optimistic like `move`: closed now, rolled back if GitHub refuses.
    public func close(_ number: Int, reason: IssueCloseReason) async {
        guard let original = issue(number) else { return }
        let status: IssueStatus = reason == .completed ? .done : .notPlanned
        update(number) { $0.status = status }
        do {
            try await github.closeIssue(number, reason: reason, in: repository)
        } catch {
            update(number) {
                if $0.status == status { $0.status = original.status }
            }
            logger.error("Close failed: \(error.localizedDescription)")
            errorMessage = error.localizedDescription
        }
    }

    public func canStopAgent(on number: Int) -> Bool {
        activeRun(on: number) != nil
    }

    public func stopAgent(on number: Int) async {
        guard let run = activeRun(on: number) else { return }
        workspace.markStoppedByUser(run.id, at: Date())
        await runner.stop(runID: run.id)
    }

    public func run(_ role: AgentRole, on number: Int) {
        guard
            !workspace.isPaused,
            !workspace.settings(for: repository.id).isPaused
        else {
            errorMessage = text.pausedRun
            return
        }
        let start = ManualStart(
            repositoryID: repository.id,
            issueNumber: number,
            role: role
        )
        if !workspace.manualStarts.contains(start) {
            workspace.manualStarts.append(start)
        }
        wake(repository.id)
    }

    public func canRun(on number: Int) -> Bool {
        guard let issue = issue(number) else { return false }
        return !Self.closedStatuses.contains(issue.status)
            && activeRun(on: number) == nil
    }

    public func moveToTodo(_ number: Int) {
        Task { await move(number, to: .todo) }
    }

    /// Optimistic: the board changes now and rolls back if GitHub refuses.
    public func move(_ number: Int, to status: IssueStatus) async {
        guard Self.userStatuses.contains(status) else {
            errorMessage = text.refusedDrop
            return
        }
        guard let original = issue(number), original.status != status else {
            return
        }
        update(number) { $0.status = status }
        do {
            try await github.setStatus(status, of: original)
        } catch {
            update(number) {
                if $0.status == status { $0.status = original.status }
            }
            logger.error("Move failed: \(error.localizedDescription)")
            errorMessage = error.localizedDescription
        }
    }

    // MARK: New issue

    public func beginNewIssue(in status: IssueStatus) {
        draftStatus = status
        draftTitle = ""
        draftBody = ""
        isNewIssuePresented = true
    }

    public func submitNewIssue() async {
        let title = draftTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return }
        do {
            let created = try await github.createIssue(
                title: title,
                body: draftBody,
                in: repository
            )
            workspace.issues[repository.id, default: []].append(created)
            isNewIssuePresented = false
            if draftStatus != created.status {
                try await github.setStatus(draftStatus, of: created)
                update(created.number) { $0.status = draftStatus }
            }
        } catch {
            logger.error("New issue failed: \(error.localizedDescription)")
            errorMessage = error.localizedDescription
        }
    }

    // MARK: Inspector

    public var inspector: IssueInspectorContent? {
        guard
            let number = selectedIssueNumber,
            let issue = issue(number)
        else { return nil }
        let ref = branch(for: issue).map { "#\(number) · \($0)" }
            ?? "#\(number)"
        return IssueInspectorContent(
            number: number,
            ref: ref,
            title: issue.title,
            body: issue.body
                .trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? nil : markdown(issue.body),
            comments: commentContents(for: number),
            progress: workspace.progress(for: issue),
            needs: workspace.question(for: issue).map(needsContent),
            history: workspace.history[repository.id]?[number] ?? [],
            assignees: issue.assignees.isEmpty
                ? text.unassigned
                : issue.assignees.formatted(),
            stackParent: IssueStack.parent(of: number, in: stacks)
                .map { stackLink($0, prefix: text.stackedOn) },
            stackChild: IssueStack.child(of: number, in: stacks)
                .map { stackLink($0, prefix: text.stackedBelow) }
        )
    }

    public func sendAnswer() async {
        guard
            let number = selectedIssueNumber,
            let issue = issue(number),
            let question = workspace.question(for: issue),
            let answer = effectiveAnswer(for: question)
        else { return }
        do {
            let comment = try await github.postComment(
                answer,
                on: number,
                in: repository
            )
            workspace.comments[repository.id, default: [:]][
                number,
                default: []
            ].append(comment)
            if issue.isBlocked {
                try await github.removeLabel(
                    IssueLabel.blocked,
                    from: number,
                    in: repository
                )
                update(number) { issue in
                    issue.labels.removeAll { $0 == IssueLabel.blocked }
                }
            }
            workspace.questions.removeAll { $0.id == question.id }
            answerSelection = nil
        } catch {
            logger.error("Answer failed: \(error.localizedDescription)")
            errorMessage = error.localizedDescription
        }
    }

    public var canPostComment: Bool {
        !trimmedDraft.isEmpty
            && !isPostingComment
            && selectedIssueNumber != nil
    }

    public func postComment() async {
        guard canPostComment, let number = selectedIssueNumber else { return }
        isPostingComment = true
        defer { isPostingComment = false }
        do {
            let comment = try await github.postComment(
                trimmedDraft,
                on: number,
                in: repository
            )
            workspace.comments[repository.id, default: [:]][
                number,
                default: []
            ].append(comment)
            commentDraft = ""
        } catch {
            logger.error("Comment failed: \(error.localizedDescription)")
            errorMessage = text.commentFailed
        }
    }

    // MARK: GitHub links

    public func url(for number: Int) -> URL? {
        URL(string: "https://github.com/\(repository.id)/issues/\(number)")
    }

    public func copyLink(of number: Int) {
        guard let url = url(for: number) else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(url.absoluteString, forType: .string)
    }

    // MARK: Groups

    private var stacks: [IssueStack] {
        workspace.settings(for: repository.id).stacks ?? []
    }

    public var groups: [BoardGroupContent] {
        stacks.map {
            BoardGroupContent(id: $0.id, name: $0.name, count: $0.issues.count)
        }
    }

    private var trimmedGroupName: String {
        groupNameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public var canCreateGroup: Bool {
        !trimmedGroupName.isEmpty
            && trimmedGroupName.count <= Self.maximumGroupNameLength
    }

    public func toggleChecked(_ number: Int) {
        if !checkedIssues.insert(number).inserted {
            checkedIssues.remove(number)
        }
    }

    public func isInGroup(_ number: Int) -> Bool {
        IssueStack.stack(containing: number, in: stacks) != nil
    }

    public func beginNewGroup(for number: Int) {
        groupDraftIssues = groupTargets(for: number)
        groupNameDraft = ""
        isNewGroupPresented = true
    }

    public func submitNewGroup() async {
        let name = trimmedGroupName
        guard canCreateGroup else {
            if name.count > Self.maximumGroupNameLength {
                errorMessage = text.groupNameTooLong
            }
            return
        }
        guard !stacks.contains(where: {
            $0.name.compare(name, options: .caseInsensitive) == .orderedSame
        }) else {
            errorMessage = text.groupExists
            return
        }
        let numbers = groupDraftIssues
        isNewGroupPresented = false
        groupDraftIssues = []
        checkedIssues.subtract(numbers)
        let stack = IssueStack(name: name, issues: numbers)
        await leaveStacks(numbers)
        saveSettings { $0.stacks = ($0.stacks ?? []) + [stack] }
        for number in numbers {
            await addLabel(stack.label, to: number)
        }
    }

    public func addToGroup(_ id: UUID, issue number: Int) async {
        guard let stack = stacks.first(where: { $0.id == id }) else { return }
        let numbers = groupTargets(for: number).filter {
            !stack.issues.contains($0)
        }
        checkedIssues.subtract(numbers)
        guard !numbers.isEmpty else { return }
        await leaveStacks(numbers)
        saveSettings { settings in
            guard
                let index = settings.stacks?
                    .firstIndex(where: { $0.id == id })
            else { return }
            settings.stacks?[index].issues += numbers
        }
        for number in numbers {
            await addLabel(stack.label, to: number)
        }
    }

    public func removeFromGroup(_ number: Int) async {
        guard
            let stack = IssueStack.stack(containing: number, in: stacks),
            let index = stack.issues.firstIndex(of: number)
        else { return }
        let removed = Array(stack.issues[index...])
        saveSettings { settings in
            guard
                let position = settings.stacks?
                    .firstIndex(where: { $0.id == stack.id })
            else { return }
            settings.stacks?[position].issues.removeSubrange(index...)
            if settings.stacks?[position].issues.isEmpty == true {
                settings.stacks?.remove(at: position)
            }
        }
        for member in removed {
            await removeLabel(stack.label, from: member)
        }
    }

    public func deleteGroup(_ id: UUID) async {
        guard let stack = stacks.first(where: { $0.id == id }) else { return }
        saveSettings { $0.stacks?.removeAll { $0.id == id } }
        for member in stack.issues {
            await removeLabel(stack.label, from: member)
        }
    }

    /// The card, or all checked Todo cards when it is one of them, in
    /// queue order.
    private func groupTargets(for number: Int) -> [Int] {
        guard checkedIssues.contains(number) else {
            return issue(number)?.status == .todo ? [number] : []
        }
        return workspace.issues(in: repository.id, status: .todo)
            .map(\.number)
            .filter { checkedIssues.contains($0) }
    }

    /// An issue is in one group at most: leaving the old one takes the
    /// issue, and everything stacked on it, out of that group.
    private func leaveStacks(_ numbers: [Int]) async {
        for number in numbers where isInGroup(number) {
            await removeFromGroup(number)
        }
    }

    private func addLabel(_ label: String, to number: Int) async {
        do {
            try await github.addLabel(label, to: number, in: repository)
            update(number) {
                if !$0.labels.contains(label) { $0.labels.append(label) }
            }
        } catch {
            logger.error("Label failed: \(error.localizedDescription)")
            errorMessage = error.localizedDescription
        }
    }

    private func removeLabel(_ label: String, from number: Int) async {
        do {
            try await github.removeLabel(label, from: number, in: repository)
            update(number) { $0.labels.removeAll { $0 == label } }
        } catch {
            logger.error("Label failed: \(error.localizedDescription)")
            errorMessage = error.localizedDescription
        }
    }

    /// A group has started once one of its issues has a pull request or
    /// left Todo.
    private func isStarted(_ stack: IssueStack) -> Bool {
        stack.issues.contains { number in
            guard let issue = issue(number) else { return false }
            return issue.status != .todo || pullRequest(for: issue) != nil
        }
    }

    private func stackContent(
        for issue: Issue,
        showsHeader: Bool,
        headed: inout Set<UUID>
    ) -> IssueCardStack? {
        guard
            let stack = IssueStack.stack(containing: issue.number, in: stacks),
            let index = stack.issues.firstIndex(of: issue.number)
        else { return nil }
        let isFirstShown = showsHeader && headed.insert(stack.id).inserted
        return IssueCardStack(
            id: stack.id,
            chip: text.stackChip(
                name: stack.name,
                position: index + 1,
                total: stack.issues.count,
                parent: IssueStack.parent(of: issue.number, in: stacks)
            ),
            header: isFirstShown
                ? text.groupHeader(
                    name: stack.name,
                    count: stack.issues.count
                )
                : nil
        )
    }

    private func stackLink(_ number: Int, prefix: String) -> IssueStackLink {
        let title = issue(number)?.title ?? ""
        return IssueStackLink(
            number: number,
            title: "\(prefix) #\(number) · \(title)"
        )
    }

    // MARK: Helpers

    private var trimmedDraft: String {
        commentDraft.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func commentContents(for number: Int) -> [IssueCommentContent] {
        let comments = workspace.comments[repository.id]?[number] ?? []
        return comments.sorted { $0.createdAt < $1.createdAt }.map {
            IssueCommentContent(
                id: $0.id,
                author: $0.marker == nil && $0.isFromAgent
                    ? text.agentAuthor : $0.author,
                date: $0.createdAt.formatted(.relative(presentation: .named)),
                body: markdown($0.body),
                agentRole: $0.marker?.role
            )
        }
    }

    private func markdown(_ text: String) -> [MarkdownBlock] {
        if let cached = markdownCache[text] { return cached }
        let blocks = MarkdownParser.blocks(from: text)
        markdownCache[text] = blocks
        return blocks
    }

    private func activeRun(on number: Int) -> AgentRun? {
        workspace.activeRuns(in: repository.id)
            .filter { $0.issueNumber == number }
            .max { $0.startedAt < $1.startedAt }
    }

    private func issue(_ number: Int) -> Issue? {
        workspace.issues[repository.id]?.first { $0.number == number }
    }

    private func update(_ number: Int, _ change: (inout Issue) -> Void) {
        guard
            let index = workspace.issues[repository.id]?
                .firstIndex(where: { $0.number == number })
        else { return }
        change(&workspace.issues[repository.id, default: []][index])
    }

    private func matchesSearch(_ issue: Issue) -> Bool {
        var query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        if query.hasPrefix("#") { query.removeFirst() }
        guard !query.isEmpty else { return true }
        return issue.title.localizedCaseInsensitiveContains(query)
            || String(issue.number).contains(query)
    }

    private func subtitle(for status: IssueStatus) -> String? {
        switch status {
        case .backlog: text.backlogSubtitle
        case .todo: text.todoSubtitle
        case .inReview: text.inReviewSubtitle
        default: nil
        }
    }

    private func pullRequest(for issue: Issue) -> PullRequest? {
        guard let number = issue.pullRequestNumber else { return nil }
        return workspace.pullRequests[repository.id]?
            .first { $0.number == number }
    }

    private func branch(for issue: Issue) -> String? {
        if let branch = pullRequest(for: issue)?.headBranch { return branch }
        return workspace.runs
            .filter {
                $0.repositoryID == repository.id
                    && $0.issueNumber == issue.number
                    && $0.branch != nil
            }
            .max { $0.startedAt < $1.startedAt }?
            .branch
    }

    private func card(
        for issue: Issue,
        queueIndex: Int,
        showsHeader: Bool,
        headed: inout Set<UUID>
    ) -> IssueCardContent {
        let pullRequest = pullRequest(for: issue)
        return IssueCardContent(
            number: issue.number,
            ref: "#\(issue.number)",
            typeName: issue.type?.rawValue,
            isReady: issue.isReady,
            title: issue.title,
            progress: workspace.progress(for: issue),
            footer: footer(
                for: issue,
                queueIndex: queueIndex,
                pullRequest: pullRequest
            ),
            pullRequest: issue.pullRequestNumber.map {
                IssueCardPullRequest(
                    number: $0,
                    checks: pullRequest?.checks ?? CheckState.none
                )
            },
            stack: stackContent(
                for: issue,
                showsHeader: showsHeader,
                headed: &headed
            ),
            isChecked: checkedIssues.contains(issue.number)
        )
    }

    /// Needs beats role beats note.
    private func footer(
        for issue: Issue,
        queueIndex: Int,
        pullRequest: PullRequest?
    ) -> IssueCardFooter {
        if workspace.question(for: issue) != nil {
            return .needs(text.needsYou)
        }
        let active = workspace.activeRuns(in: repository.id)
            .filter { $0.issueNumber == issue.number }
            .max { $0.startedAt < $1.startedAt }
        if let active {
            return .role(active.role, running: active.state == .running)
        }
        switch issue.status {
        case .backlog:
            return issue.author == workspace.account
                ? .note(text.filedByYou) : .none
        case .todo:
            return .note(queueIndex == 0 ? text.nextUp : text.queued)
        case .inReview:
            return pullRequest?.checks == .passing
                ? .note(text.checksPassed) : .none
        case .done:
            return issue.pullRequestNumber != nil
                ? .note(text.mergedByYou) : .none
        case .inProgress, .notPlanned, .duplicate:
            return .none
        }
    }

    private func needsContent(for question: Question) -> NeedsYouContent {
        let role = question.role.name
        switch question.kind {
        case .answer:
            return NeedsYouContent(
                title: String(
                    localized: "Board.NeedsYou.QuestionTitle",
                    defaultValue: "\(role) has a question"
                ),
                prompt: question.prompt,
                options: question.options,
                primaryTitle: text.sendAnswer,
                secondaryTitle: text.replyOnGitHub
            )
        }
    }

    /// The first option counts as chosen until the user picks another.
    private func effectiveAnswer(for question: Question) -> String? {
        if let answerSelection, question.options.contains(answerSelection) {
            return answerSelection
        }
        return question.options.first
    }
}

/// Fixed content for previews of states the workspace can't easily show.
@Observable
public final class MockBoardViewModel: BoardViewModel {
    public var text = BoardText()
    public var searchText = ""
    public var showsClosed = false
    public var selectedIssueNumber: Int?
    public var isInspectorPresented = false
    public var isNewIssuePresented = false
    public var draftTitle = ""
    public var draftBody = ""
    public var answerSelection: String?
    public var commentDraft = ""
    public var errorMessage: String?
    public var dropTarget: IssueStatus?
    public var checkedIssues: Set<Int> = []
    public var isNewGroupPresented = false
    public var groupNameDraft = ""
    public var groups: [BoardGroupContent] = []
    public var isPostingComment = false
    public var columns: [BoardColumnContent]
    public var inspector: IssueInspectorContent?
    public var canCreateIssue = false
    public var canCreateGroup = false
    public var isLoading = false
    public var loadError: String?
    public var isRefreshing = false
    public private(set) var refreshCount = 0
    public var canPostComment: Bool {
        !commentDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !isPostingComment
            && selectedIssueNumber != nil
    }

    public init(
        columns: [BoardColumnContent] = [],
        inspector: IssueInspectorContent? = nil
    ) {
        self.columns = columns
        self.inspector = inspector
    }

    public func refresh() async { refreshCount += 1 }
    public func select(_ number: Int) { selectedIssueNumber = number }
    public func deselect() {
        selectedIssueNumber = nil
        isInspectorPresented = false
        answerSelection = nil
        commentDraft = ""
    }
    public func beginNewIssue(in status: IssueStatus) {}
    public func submitNewIssue() async {}
    public func dragItem(for number: Int) -> IssueDragItem {
        IssueDragItem(repositoryID: "", number: number)
    }
    public func drop(
        _ items: [IssueDragItem],
        on status: IssueStatus,
        before target: Int?
    ) -> Bool { false }
    public func moveToTodo(_ number: Int) {}
    public func moveInQueue(_ number: Int, before target: Int?) {}
    public func close(_ number: Int, reason: IssueCloseReason) async {}
    public func canStopAgent(on number: Int) -> Bool { false }
    public func stopAgent(on number: Int) async {}
    public func run(_ role: AgentRole, on number: Int) {}
    public func canRun(on number: Int) -> Bool { true }
    public func sendAnswer() async {}
    public func postComment() async {}
    public func url(for number: Int) -> URL? { nil }
    public func copyLink(of number: Int) {}
    public func toggleChecked(_ number: Int) {
        if !checkedIssues.insert(number).inserted {
            checkedIssues.remove(number)
        }
    }
    public func beginNewGroup(for number: Int) {}
    public func submitNewGroup() async {}
    public func addToGroup(_ id: UUID, issue number: Int) async {}
    public func isInGroup(_ number: Int) -> Bool { false }
    public func removeFromGroup(_ number: Int) async {}
    public func deleteGroup(_ id: UUID) async {}
}
