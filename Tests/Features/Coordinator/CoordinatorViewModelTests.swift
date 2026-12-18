import Foundation
import Testing
@testable import ProjectManager

@MainActor
struct CoordinatorViewModelTests {
    private let repository = DemoData.fieldnote

    private func makeModel(
        workspace: Workspace = Workspace(),
        coordinator: MockCoordinatorService = MockCoordinatorService(),
        store: MockSettingsStore = MockSettingsStore(),
        localPath: String? = nil
    ) -> DefaultCoordinatorViewModel {
        if let localPath {
            workspace.settings.repositories.append(
                RepositorySettings(
                    repositoryID: repository.id,
                    localPath: localPath
                )
            )
        }
        return DefaultCoordinatorViewModel(
            workspace: workspace,
            repository: repository,
            coordinator: coordinator,
            settingsStore: store
        )
    }

    @Test func startOpensAndLoadsTranscriptAndProposal() async {
        let workspace = Workspace()
        let message = CoordinatorMessage(
            id: "1",
            author: .coordinator,
            text: "Hi",
            date: nil
        )
        let coordinator = MockCoordinatorService(
            messages: [repository.id: [message]]
        )
        var proposal = AppSettings.defaults
        proposal.claudePath = "/bin/claude"
        let model = makeModel(
            workspace: workspace,
            coordinator: coordinator,
            store: MockSettingsStore(proposal: proposal),
            localPath: "/tmp/clone"
        )
        await model.start()
        #expect(await coordinator.calls.contains("open \(repository.id)"))
        #expect(
            await coordinator.openedClones == [URL(filePath: "/tmp/clone")]
        )
        #expect(model.messages == [message])
        #expect(model.proposalLines.contains { $0.kind == .added })
        #expect(model.proposalLines.allSatisfy { $0.kind != .unchanged })
    }

    @Test func blocksParseMarkdownAndAreCached() {
        let message = CoordinatorMessage(
            id: "1",
            author: .coordinator,
            text: "- one\n\n```\nlet x = 1\n```",
            date: nil
        )
        let model = makeModel()
        let first = model.blocks(for: message)
        let second = model.blocks(for: message)
        #expect(first.contains { block in
            if case .listItem = block { true } else { false }
        })
        #expect(first.contains(.code("let x = 1")))
        #expect(second == first)
    }

    @Test func missingFolderShowsErrorAndNeverOpens() async {
        let coordinator = MockCoordinatorService()
        let model = makeModel(coordinator: coordinator)
        await model.start()
        #expect(model.errorMessage == model.text.noFolder)
        #expect(await coordinator.openedClones.isEmpty)
    }

    @Test func unavailableRexUsesTerminalAndFollowsTranscript() async {
        let message = CoordinatorMessage(
            id: "1",
            author: .coordinator,
            text: "Hi",
            date: nil
        )
        let coordinator = MockCoordinatorService(
            available: false,
            messages: [repository.id: [message]]
        )
        let model = makeModel(coordinator: coordinator, localPath: "/tmp/c")
        await model.start()
        #expect(model.mode == .terminal)
        #expect(model.messages == [message])
        #expect(!(await coordinator.calls.contains("open \(repository.id)")))
    }

    @Test func canSendIsFalseInTerminalMode() async {
        let model = makeModel(
            coordinator: MockCoordinatorService(available: false),
            localPath: "/tmp/c"
        )
        await model.start()
        model.draft = "hello"
        #expect(!model.canSend)
    }

    @Test func openTerminalReturnsScriptURL() async {
        let coordinator = MockCoordinatorService(available: false)
        let url = URL(filePath: "/tmp/x.command")
        await coordinator.setTerminalURL(url)
        let model = makeModel(coordinator: coordinator, localPath: "/tmp/c")
        #expect(await model.openTerminal() == url)
        #expect(
            await coordinator.openedClones == [URL(filePath: "/tmp/c")]
        )
    }

    @Test func openTerminalFailureSetsErrorMessage() async {
        let coordinator = MockCoordinatorService(available: false)
        await coordinator.setError(.sendFailed("boom"))
        let model = makeModel(coordinator: coordinator, localPath: "/tmp/c")
        #expect(await model.openTerminal() == nil)
        #expect(model.errorMessage != nil)
    }

    @Test func sendClearsDraftAndSends() async {
        let coordinator = MockCoordinatorService()
        let model = makeModel(coordinator: coordinator)
        model.draft = "  hello "
        await model.send()
        #expect(model.draft.isEmpty)
        #expect(await coordinator.calls == ["send \(repository.id) hello"])
    }

    @Test func sendFailureKeepsDraftAndShowsError() async {
        let coordinator = MockCoordinatorService()
        await coordinator.setError(.sessionMissing)
        let model = makeModel(coordinator: coordinator)
        model.draft = "hello"
        await model.send()
        #expect(model.draft == "hello")
        #expect(model.errorMessage != nil)
    }

    @Test func applyMovesProposalIntoSettings() async {
        var proposal = AppSettings.defaults
        proposal.claudePath = "/bin/claude"
        let workspace = Workspace(settingsProposal: proposal)
        let model = makeModel(
            workspace: workspace,
            store: MockSettingsStore(proposal: proposal)
        )
        await model.applyProposal()
        #expect(workspace.settings.claudePath == "/bin/claude")
        #expect(workspace.settingsProposal == nil)
    }

    @Test func discardClearsProposal() async {
        let workspace = Workspace(settingsProposal: .defaults)
        let store = MockSettingsStore(proposal: .defaults)
        let model = makeModel(workspace: workspace, store: store)
        await model.discardProposal()
        #expect(workspace.settingsProposal == nil)
        #expect(await store.calls.contains("discardProposal"))
    }
}
