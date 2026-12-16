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
    public var unavailableTitle = String(
        localized: "Coordinator.Unavailable.Title",
        defaultValue: "Rex is not running"
    )
    public var unavailableDescription = String(
        localized: "Coordinator.Unavailable.Description",
        defaultValue: "Start Rex, then open this tab again. Try rex ls."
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
    var isAvailable: Bool { get }
    var draft: String { get set }
    var canSend: Bool { get }
    var errorMessage: String? { get set }
    func start() async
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

    public var draft = ""
    public var isAvailable = true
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
        !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public func start() async {
        isAvailable = await coordinator.isAvailable()
        guard isAvailable else { return }
        guard
            let path = workspace.settings(for: repository.id).localPath
        else {
            errorMessage = text.noFolder
            return
        }
        do {
            try await coordinator.open(
                for: repository,
                clone: URL(filePath: path)
            )
        } catch {
            errorMessage = error.localizedDescription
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
    public var isAvailable: Bool
    public var draft = ""
    public var errorMessage: String?
    public let text = CoordinatorText.standard
    public let title = "Coordinator"
    public let subtitle = "Rex session pm-tabbook · Sonnet 5.5"

    public var canSend: Bool { !draft.isEmpty }

    public init(
        messages: [CoordinatorMessage] = [],
        proposalLines: [DiffLine] = [],
        isAvailable: Bool = true
    ) {
        self.messages = messages
        self.proposalLines = proposalLines
        self.isAvailable = isAvailable
    }

    public func start() async {}
    public func send() async {}
    public func applyProposal() async {}
    public func discardProposal() async {}
}
