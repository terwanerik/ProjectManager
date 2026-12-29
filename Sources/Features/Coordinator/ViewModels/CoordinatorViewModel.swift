import Foundation
import Observation

public struct CoordinatorText {
    public var title = String(
        localized: "Coordinator.Title",
        defaultValue: "Coordinator"
    )
    public var placeholder = String(
        localized: "Coordinator.Composer.Placeholder",
        defaultValue: "Message the coordinator"
    )
    public var send = String(
        localized: "Coordinator.Composer.Send",
        defaultValue: "Send"
    )
    public var proposalTitle = String(
        localized: "Coordinator.Proposal.Title",
        defaultValue: "Proposed change"
    )
    public var apply = String(
        localized: "Coordinator.Proposal.Apply",
        defaultValue: "Apply"
    )
    public var discard = String(
        localized: "Coordinator.Proposal.Discard",
        defaultValue: "Discard"
    )
    public var terminalNote = String(
        localized: "Coordinator.Terminal.Note",
        defaultValue: """
            Rex isn't running, so the Coordinator runs in Terminal. \
            Its replies and proposed settings show here.
            """
    )
    public var openTerminalTitle = String(
        localized: "Coordinator.Terminal.OpenTitle",
        defaultValue: "Open in Terminal"
    )
    public var noFolder = String(
        localized: "Coordinator.NoFolder",
        defaultValue: """
            Choose this repository's local folder in its settings \
            to use the Coordinator.
            """
    )

    public static let standard = CoordinatorText()

    public init() {}
}

@MainActor
public protocol CoordinatorViewModel: AnyObject, Observable {
    var text: CoordinatorText { get }
    var title: String { get }
    var subtitle: String { get }
    var messages: [CoordinatorMessage] { get }
    var proposalLines: [DiffLine] { get }
    var mode: CoordinatorMode { get }
    var draft: String { get set }
    var canSend: Bool { get }
    var errorMessage: String? { get set }
    func blocks(for message: CoordinatorMessage) -> [MarkdownBlock]
    func start() async
    func openTerminal() async -> URL?
    func send() async
    func applyProposal() async
    func discardProposal() async
}

@Observable
public final class DefaultCoordinatorViewModel: CoordinatorViewModel {
    private let workspace: Workspace
    private let repository: Repository
    private let coordinator: any CoordinatorService
    private let store: any SettingsStore
    @ObservationIgnored private var markdownCache: [String: [MarkdownBlock]]
        = [:]

    public var draft = ""
    public var mode = CoordinatorMode.rex
    public var errorMessage: String?
    public let text = CoordinatorText.standard

    public init(
        workspace: Workspace,
        repository: Repository,
        coordinator: any CoordinatorService,
        settingsStore: any SettingsStore
    ) {
        self.workspace = workspace
        self.repository = repository
        self.coordinator = coordinator
        self.store = settingsStore
    }

    public var title: String { text.title }

    public var subtitle: String {
        let model = workspace.settings(for: repository.id)
            .model(for: .coordinator).displayName
        let name = repository.name.lowercased()
        return String(
            localized: "Coordinator.Subtitle",
            defaultValue: "Rex session pm-\(name) · \(model)"
        )
    }

    public var messages: [CoordinatorMessage] {
        workspace.coordinator[repository.id] ?? []
    }

    public var proposalLines: [DiffLine] {
        guard let proposal = workspace.settingsProposal else { return [] }
        return SettingsDiff.lines(from: workspace.settings, to: proposal)
            .filter { $0.kind != .unchanged }
    }

    public var canSend: Bool {
        mode == .rex
            && !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public func blocks(for message: CoordinatorMessage) -> [MarkdownBlock] {
        if let cached = markdownCache[message.text] { return cached }
        let blocks = MarkdownParser.blocks(from: message.text)
        markdownCache[message.text] = blocks
        return blocks
    }

    public func start() async {
        mode = await coordinator.isAvailable() ? .rex : .terminal
        guard let clone = cloneURL() else {
            errorMessage = text.noFolder
            return
        }
        if mode == .rex {
            do {
                try await coordinator.open(for: repository, clone: clone)
            } catch {
                errorMessage = error.localizedDescription
            }
        }
        let transcript = await coordinator.transcript(for: repository)
        let proposals = await store.proposals()
        let proposalsTask = Task { await self.follow(proposals: proposals) }
        await withTaskCancellationHandler {
            await follow(transcript: transcript)
            await proposalsTask.value
        } onCancel: {
            proposalsTask.cancel()
        }
    }

    public func openTerminal() async -> URL? {
        guard let clone = cloneURL() else {
            errorMessage = text.noFolder
            return nil
        }
        do {
            let url = try await coordinator.openInTerminal(
                for: repository,
                clone: clone
            )
            errorMessage = nil
            return url
        } catch {
            errorMessage = error.localizedDescription
            return nil
        }
    }

    private func cloneURL() -> URL? {
        workspace.settings(for: repository.id).localPath
            .map { URL(filePath: $0) }
    }

    private func follow(
        transcript: AsyncStream<[CoordinatorMessage]>
    ) async {
        for await messages in transcript {
            workspace.coordinator[repository.id] = messages
        }
    }

    private func follow(proposals: AsyncStream<AppSettings?>) async {
        for await proposal in proposals {
            workspace.settingsProposal = proposal
        }
    }

    public func send() async {
        let sent = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !sent.isEmpty else { return }
        draft = ""
        do {
            try await coordinator.send(sent, to: repository)
            errorMessage = nil
        } catch {
            draft = sent
            errorMessage = error.localizedDescription
        }
    }

    public func applyProposal() async {
        do {
            try await store.applyProposal()
            workspace.settings = try await store.load()
            workspace.settingsProposal = nil
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    public func discardProposal() async {
        do {
            try await store.discardProposal()
            workspace.settingsProposal = nil
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

@Observable
public final class MockCoordinatorViewModel: CoordinatorViewModel {
    public var messages: [CoordinatorMessage]
    public var proposalLines: [DiffLine]
    public var mode: CoordinatorMode
    public var draft = ""
    public var errorMessage: String?
    public let text = CoordinatorText.standard
    public let title = "Coordinator"
    public let subtitle =
        "Rex session pm-fieldnote · \(ModelChoice.sonnet.displayName)"

    public var canSend: Bool { mode == .rex && !draft.isEmpty }

    public init(
        messages: [CoordinatorMessage] = [],
        proposalLines: [DiffLine] = [],
        mode: CoordinatorMode = .rex
    ) {
        self.messages = messages
        self.proposalLines = proposalLines
        self.mode = mode
    }

    public func blocks(for message: CoordinatorMessage) -> [MarkdownBlock] {
        MarkdownParser.blocks(from: message.text)
    }

    public func start() async {}
    public func openTerminal() async -> URL? { nil }
    public func send() async {}
    public func applyProposal() async {}
    public func discardProposal() async {}
}
