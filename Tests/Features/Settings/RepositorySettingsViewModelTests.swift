import Foundation
import Testing
@testable import ProjectManager

@MainActor
struct RepositorySettingsViewModelTests {
    private let repository = DemoData.fieldnote

    private func makeModel(
        store: MockSettingsStore = MockSettingsStore(),
        workspace: Workspace = Workspace(),
        local: MockLocalRepositoryService = MockLocalRepositoryService()
    ) -> DefaultRepositorySettingsViewModel {
        DefaultRepositorySettingsViewModel(
            workspace: workspace,
            repository: repository,
            settingsStore: store,
            paths: AppPaths(
                root: URL.temporaryDirectory.appending(path: UUID().uuidString)
            ),
            localRepositories: local
        )
    }

    @Test func modelGroupsSplitLatestFromPinned() {
        let groups = makeModel().modelGroups
        #expect(groups.map(\.title) == ["Latest", "Pinned"])
        #expect(groups.first?.choices == ModelChoice.latest)
        #expect(groups.last?.choices == ModelChoice.pinned)
    }

    @Test func allEffortLevelsAreOffered() {
        #expect(makeModel().effortLevels == EffortLevel.allCases)
    }

    @Test func settingAnEffortChangesOnlyThatRole() {
        let model = makeModel()
        model.setEffort(.high, for: .code)
        #expect(model.effort(for: .code) == .high)
        for role in AgentRole.allCases where role != .code {
            #expect(model.effort(for: role) == .medium)
        }
    }

    @Test func defaultTimeLimitIsAnOption() {
        let limit = RepositorySettings.defaults(for: repository.id)
            .timeLimitMinutes
        let values = makeModel().timeLimitOptions.map(\.value)
        #expect(values.contains(limit))
    }

    @Test func mockDefaultTimeLimitIsAnOption() {
        let settings = RepositorySettings.defaults(for: repository.id)
        let model = MockRepositorySettingsViewModel(settings: settings)
        let values = model.timeLimitOptions.map(\.value)
        #expect(values.contains(settings.timeLimitMinutes))
    }

    @Test func folderOfAnotherRepositoryIsRejectedAndNothingSaved() async {
        let store = MockSettingsStore()
        let model = makeModel(
            store: store,
            local: MockLocalRepositoryService(
                result: LocalRepository(
                    root: URL(filePath: "/work/x"),
                    gitHubID: "someone/else"
                )
            )
        )
        await model.setLocalFolder(URL(filePath: "/work/x"))
        #expect(model.errorMessage?.contains("someone/else") == true)
        #expect(model.settings.localPath == nil)
        #expect(await store.calls.isEmpty)
    }

    @Test func folderOfThisRepositoryIsSaved() async {
        let store = MockSettingsStore()
        let model = makeModel(
            store: store,
            local: MockLocalRepositoryService(
                result: LocalRepository(
                    root: URL(filePath: "/Users/sam/Developer/Fieldnote"),
                    gitHubID: repository.id.uppercased()
                )
            )
        )
        await model.setLocalFolder(
            URL(filePath: "/Users/sam/Developer/Fieldnote")
        )
        #expect(model.errorMessage == nil)
        #expect(model.settings.localPath == "/Users/sam/Developer/Fieldnote")
        let saved = await store.settings.settings(for: repository.id)
        #expect(saved.localPath == "/Users/sam/Developer/Fieldnote")
    }

    @Test func savesChangedSettingsThroughTheStore() async {
        let store = MockSettingsStore()
        let workspace = Workspace()
        let model = makeModel(store: store, workspace: workspace)
        model.settings.attemptLimit = 5
        await model.save()
        let saved = await store.settings
        #expect(saved.settings(for: repository.id).attemptLimit == 5)
        #expect(workspace.settings(for: repository.id).attemptLimit == 5)
    }

    @Test func listedUsersAreParsedOnSave() async {
        let store = MockSettingsStore()
        let model = makeModel(store: store)
        model.allowsListedOnly = true
        model.allowedUsersText = "ada, grace  linus"
        await model.save()
        let saved = await store.settings.settings(for: repository.id)
        #expect(saved.allowedUsers == .list(["ada", "grace", "linus"]))
        model.allowsListedOnly = false
        #expect(model.settings.allowedUsers == .collaborators)
    }

    @Test func saveFailureShowsMessage() async {
        let store = MockSettingsStore()
        await store.setError(.writeFailed("disk"))
        let model = makeModel(store: store)
        await model.save()
        #expect(model.errorMessage != nil)
    }

    @Test func deleteMemoryRemovesTheFolder() throws {
        let model = makeModel()
        try FileManager.default.createDirectory(
            at: model.memoryURL,
            withIntermediateDirectories: true
        )
        model.deleteMemory()
        #expect(!FileManager.default.fileExists(atPath: model.memoryURL.path))
    }

    @Test func revealMemoryCreatesTheFolder() {
        let model = makeModel()
        let url = model.revealMemory()
        var isDirectory: ObjCBool = false
        #expect(
            FileManager.default.fileExists(
                atPath: url.path,
                isDirectory: &isDirectory
            )
        )
        #expect(isDirectory.boolValue)
        #expect(url == model.memoryURL)
        #expect(model.errorMessage == nil)
    }

    @Test func detectFillsAndSavesBothCommands() async {
        let store = MockSettingsStore()
        let local = MockLocalRepositoryService()
        await local.setDetected(
            VerifyCommands(build: " make build ", test: "make test")
        )
        let model = makeModel(store: store, local: local)
        model.settings.localPath = "/Users/sam/Developer/Fieldnote"
        await model.detectCommands()
        #expect(model.errorMessage == nil)
        #expect(model.buildCommandText == "make build")
        #expect(model.testCommandText == "make test")
        let saved = await store.settings.settings(for: repository.id)
        #expect(saved.buildCommand == "make build")
        #expect(saved.testCommand == "make test")
    }

    @Test func detectFailureShowsMessageAndKeepsCommands() async {
        let store = MockSettingsStore()
        let local = MockLocalRepositoryService()
        await local.setDetectError(.noBuildSystem)
        let model = makeModel(store: store, local: local)
        model.settings.localPath = "/Users/sam/Developer/Fieldnote"
        model.buildCommandText = "make"
        await model.detectCommands()
        #expect(model.errorMessage != nil)
        #expect(model.buildCommandText == "make")
        #expect(await store.calls.isEmpty)
    }

    @Test func detectWithoutLocalFolderShowsMessage() async {
        let model = makeModel()
        await model.detectCommands()
        #expect(model.errorMessage == model.text.noLocalFolder)
    }

    @Test func clearingACommandFieldStoresNil() {
        let model = makeModel()
        model.buildCommandText = "make"
        #expect(model.settings.buildCommand == "make")
        model.buildCommandText = "  "
        #expect(model.settings.buildCommand == nil)
        #expect(model.buildCommandText.isEmpty)
        model.testCommandText = ""
        #expect(model.settings.testCommand == nil)
    }
}
