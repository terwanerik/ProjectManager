import Foundation
import Observation
import OSLog

public struct RepositorySettingsText {
    public var models = String(
        localized: "Settings.Repository.Models",
        defaultValue: "Models"
    )
    public var modelsLatest = String(
        localized: "Settings.Repository.ModelsLatest",
        defaultValue: "Latest"
    )
    public var modelsPinned = String(
        localized: "Settings.Repository.ModelsPinned",
        defaultValue: "Pinned"
    )
    public var modelLabel = String(
        localized: "Settings.Repository.ModelLabel",
        defaultValue: "Model"
    )
    public var effortLabel = String(
        localized: "Settings.Repository.EffortLabel",
        defaultValue: "Effort"
    )
    public var pipeline = String(
        localized: "Settings.Repository.Pipeline",
        defaultValue: "Pipeline"
    )
    public var pollInterval = String(
        localized: "Settings.Repository.PollInterval",
        defaultValue: "Check GitHub every"
    )
    public var attemptLimit = String(
        localized: "Settings.Repository.AttemptLimit",
        defaultValue: "Attempts before asking you"
    )
    public var timeLimit = String(
        localized: "Settings.Repository.TimeLimit",
        defaultValue: "Stop a run after"
    )
    public var safety = String(
        localized: "Settings.Repository.Safety",
        defaultValue: "Safety"
    )
    public var allowedUsers = String(
        localized: "Settings.Repository.AllowedUsers",
        defaultValue: "Who can start agents"
    )
    public var allowedUsersHint = String(
        localized: "Settings.Repository.AllowedUsersHint",
        defaultValue: "Text from anyone else waits for you"
    )
    public var collaborators = String(
        localized: "Settings.Repository.Collaborators",
        defaultValue: "Collaborators"
    )
    public var listedUsers = String(
        localized: "Settings.Repository.ListedUsers",
        defaultValue: "Listed users"
    )
    public var listedUsersPlaceholder = String(
        localized: "Settings.Repository.ListedUsersPlaceholder",
        defaultValue: "Logins, separated by commas"
    )
    public var buildAndTest = String(
        localized: "Settings.Repository.BuildAndTest",
        defaultValue: "Build and test"
    )
    public var buildCommand = String(
        localized: "Settings.Repository.BuildCommand",
        defaultValue: "Build command"
    )
    public var testCommand = String(
        localized: "Settings.Repository.TestCommand",
        defaultValue: "Test command"
    )
    public var buildAndTestHint = String(
        localized: "Settings.Repository.BuildAndTestHint",
        defaultValue: "The Code agent runs these locally, through Build and Test subagents, before it opens a pull request."
    )
    public var detect = String(
        localized: "Settings.Repository.Detect",
        defaultValue: "Detect"
    )
    public var noLocalFolder = String(
        localized: "Settings.Repository.NoLocalFolder",
        defaultValue: "Choose the local folder first."
    )
    public var memory = String(
        localized: "Settings.Repository.Memory",
        defaultValue: "Memory"
    )
    public var memoryNotes = String(
        localized: "Settings.Repository.MemoryNotes",
        defaultValue: "Notes for this repository"
    )
    public var reveal = String(
        localized: "Settings.Repository.Reveal",
        defaultValue: "Reveal"
    )
    public var delete = String(
        localized: "Settings.Repository.Delete",
        defaultValue: "Delete"
    )
    public var deleteConfirmation = String(
        localized: "Settings.Repository.DeleteConfirmation",
        defaultValue: "Delete the notes for this repository?"
    )
    public var pause = String(
        localized: "Settings.Repository.Pause",
        defaultValue: "Pause agents for this repository"
    )
    public var localFolder = String(
        localized: "Settings.Repository.LocalFolder",
        defaultValue: "Local folder"
    )
    public var notSet = String(
        localized: "Settings.Repository.NotSet",
        defaultValue: "Not set"
    )
    public var chooseFolder = String(
        localized: "Settings.Repository.ChooseFolder",
        defaultValue: "Choose…"
    )

    public static let standard = RepositorySettingsText()

    public init() {}
}

@MainActor
public protocol RepositorySettingsViewModel: AnyObject, Observable {
    var title: String { get }
    var subtitle: String { get }
    var text: RepositorySettingsText { get }
    var settings: RepositorySettings { get set }
    var pollOptions: [SettingsOption] { get }
    /// The model picker's sections: latest aliases, then pinned versions.
    var modelGroups: [ModelGroup] { get }
    var effortLevels: [EffortLevel] { get }
    var timeLimitOptions: [SettingsOption] { get }
    var attemptRange: ClosedRange<Int> { get }
    var allowsListedOnly: Bool { get set }
    var allowedUsersText: String { get set }
    /// Empty text means no command (nil in the settings).
    var buildCommandText: String { get set }
    var testCommandText: String { get set }
    var memoryURL: URL { get }
    var isConfirmingMemoryDelete: Bool { get set }
    var errorMessage: String? { get set }
    var isFolderPickerPresented: Bool { get set }
    /// The local folder's path, or "Not set".
    var localFolderText: String { get }
    func effort(for role: AgentRole) -> EffortLevel
    func setEffort(_ effort: EffortLevel, for role: AgentRole)
    func save() async
    /// Fills both commands from the local folder's build system and saves.
    func detectCommands() async
    func deleteMemory()
    /// Creates the memory folder when missing, so Finder can open it.
    func revealMemory() -> URL
    func chooseFolder()
    func setLocalFolder(_ url: URL) async
    func folderPickerFailed(_ error: any Error)
}

@Observable
public final class DefaultRepositorySettingsViewModel:
    RepositorySettingsViewModel
{
    private let workspace: Workspace
    private let repository: Repository
    private let store: any SettingsStore
    private let paths: AppPaths
    private let localRepositories: any LocalRepositoryService
    @ObservationIgnored private let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "App",
        category: "RepositorySettings"
    )

    public var allowedUsersText: String
    public var isConfirmingMemoryDelete = false
    public var errorMessage: String?
    public var isFolderPickerPresented = false

    public let text = RepositorySettingsText.standard
    public let attemptRange = 1...5
    public let pollOptions: [SettingsOption] = [
        SettingsOption(
            value: 30,
            title: String(
                localized: "Settings.Repository.Poll.Seconds30",
                defaultValue: "30 seconds"
            )
        ),
        SettingsOption(
            value: 60,
            title: String(
                localized: "Settings.Repository.Poll.1",
                defaultValue: "1 minute"
            )
        ),
        SettingsOption(
            value: 300,
            title: String(
                localized: "Settings.Repository.Poll.5",
                defaultValue: "5 minutes"
            )
        ),
        SettingsOption(
            value: 900,
            title: String(
                localized: "Settings.Repository.Poll.15",
                defaultValue: "15 minutes"
            )
        )
    ]
    public var modelGroups: [ModelGroup] {
        [
            ModelGroup(
                id: "latest",
                title: text.modelsLatest,
                choices: ModelChoice.latest
            ),
            ModelGroup(
                id: "pinned",
                title: text.modelsPinned,
                choices: ModelChoice.pinned
            )
        ]
    }
    public let effortLevels = EffortLevel.allCases
    public let timeLimitOptions: [SettingsOption] = [
        SettingsOption(
            value: 30,
            title: String(
                localized: "Settings.Repository.Time.30",
                defaultValue: "30 minutes"
            )
        ),
        SettingsOption(
            value: 60,
            title: String(
                localized: "Settings.Repository.Time.60",
                defaultValue: "1 hour"
            )
        ),
        SettingsOption(
            value: 120,
            title: String(
                localized: "Settings.Repository.Time.120",
                defaultValue: "2 hours"
            )
        ),
        SettingsOption(
            value: 240,
            title: String(
                localized: "Settings.Repository.Time.240",
                defaultValue: "4 hours"
            )
        )
    ]

    public init(
        workspace: Workspace,
        repository: Repository,
        settingsStore: any SettingsStore,
        paths: AppPaths,
        localRepositories: any LocalRepositoryService
    ) {
        self.workspace = workspace
        self.repository = repository
        self.store = settingsStore
        self.paths = paths
        self.localRepositories = localRepositories
        if case .list(let users) = workspace.settings(for: repository.id)
            .allowedUsers
        {
            allowedUsersText = users.joined(separator: ", ")
        } else {
            allowedUsersText = ""
        }
    }

    public var title: String {
        String(
            localized: "Settings.Repository.Title",
            defaultValue: "Settings"
        )
    }

    public var subtitle: String { repository.id }

    public var memoryURL: URL { paths.memory(for: repository.id) }

    public var localFolderText: String { settings.localPath ?? text.notSet }

    public var settings: RepositorySettings {
        get { workspace.settings(for: repository.id) }
        set {
            var all = workspace.settings
            if let index = all.repositories.firstIndex(
                where: { $0.repositoryID == repository.id }
            ) {
                all.repositories[index] = newValue
            } else {
                all.repositories.append(newValue)
            }
            workspace.settings = all
        }
    }

    public var buildCommandText: String {
        get { settings.buildCommand ?? "" }
        set { settings.buildCommand = Self.filled(newValue) }
    }

    public var testCommandText: String {
        get { settings.testCommand ?? "" }
        set { settings.testCommand = Self.filled(newValue) }
    }

    private static func filled(_ text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    public var allowsListedOnly: Bool {
        get {
            if case .list = settings.allowedUsers { return true }
            return false
        }
        set {
            settings.allowedUsers =
                newValue ? .list(parsedUsers) : .collaborators
        }
    }

    private var parsedUsers: [String] {
        allowedUsersText
            .split { $0 == "," || $0.isWhitespace }
            .map(String.init)
    }

    public func effort(for role: AgentRole) -> EffortLevel {
        settings.effort(for: role)
    }

    public func setEffort(_ effort: EffortLevel, for role: AgentRole) {
        var efforts = settings.efforts ?? [:]
        efforts[role] = effort
        settings.efforts = efforts
    }

    public func save() async {
        if allowsListedOnly { settings.allowedUsers = .list(parsedUsers) }
        do {
            try await store.save(workspace.settings)
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    public func detectCommands() async {
        guard let path = settings.localPath else {
            errorMessage = text.noLocalFolder
            return
        }
        do {
            let found = try await localRepositories.detectCommands(
                in: URL(filePath: path)
            )
            buildCommandText = found.build
            testCommandText = found.test
        } catch {
            logger.error("Detect failed: \(error.localizedDescription)")
            errorMessage = error.localizedDescription
            return
        }
        await save()
    }

    public func chooseFolder() {
        isFolderPickerPresented = true
    }

    public func folderPickerFailed(_ error: any Error) {
        logger.error("Folder picker failed: \(error.localizedDescription)")
        errorMessage = error.localizedDescription
    }

    public func setLocalFolder(_ url: URL) async {
        let local: LocalRepository
        do {
            local = try await localRepositories.inspect(url)
        } catch {
            logger.error("Inspect failed: \(error.localizedDescription)")
            errorMessage = error.localizedDescription
            return
        }
        guard local.gitHubID.lowercased() == repository.id.lowercased()
        else {
            let found = local.gitHubID
            let expected = repository.id
            errorMessage = String(
                localized: "Settings.Repository.FolderMismatch",
                defaultValue:
                    "This folder belongs to \(found), not \(expected)."
            )
            return
        }
        settings.localPath = local.root.path
        await save()
    }

    public func revealMemory() -> URL {
        let url = memoryURL
        do {
            try FileManager.default.createDirectory(
                at: url,
                withIntermediateDirectories: true
            )
        } catch {
            logger.error(
                "Memory folder failed: \(error.localizedDescription)"
            )
            errorMessage = error.localizedDescription
        }
        return url
    }

    public func deleteMemory() {
        let url = memoryURL
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        do {
            try FileManager.default.removeItem(at: url)
        } catch {
            logger.error(
                "Memory delete failed: \(error.localizedDescription)"
            )
            errorMessage = error.localizedDescription
        }
    }
}

@Observable
public final class MockRepositorySettingsViewModel:
    RepositorySettingsViewModel
{
    public var settings: RepositorySettings
    public var allowsListedOnly = false
    public var allowedUsersText = ""
    public var buildCommandText = ""
    public var testCommandText = ""
    public var isConfirmingMemoryDelete = false
    public var errorMessage: String?
    public var isFolderPickerPresented = false
    public let title = "Settings"
    public let subtitle: String
    public let text = RepositorySettingsText.standard
    public let attemptRange = 1...5
    public let effortLevels = EffortLevel.allCases
    public let memoryURL = URL(filePath: "/tmp/memory")
    public let pollOptions: [SettingsOption]
    public let timeLimitOptions: [SettingsOption]

    public init(
        settings: RepositorySettings,
        subtitle: String = "northwind-labs/Fieldnote"
    ) {
        self.settings = settings
        self.subtitle = subtitle
        pollOptions = [
            SettingsOption(value: 30, title: "30 seconds"),
            SettingsOption(value: 60, title: "1 minute"),
            SettingsOption(value: 300, title: "5 minutes"),
            SettingsOption(value: 900, title: "15 minutes")
        ]
        timeLimitOptions = [
            SettingsOption(value: 30, title: "30 minutes"),
            SettingsOption(value: 60, title: "1 hour"),
            SettingsOption(value: 120, title: "2 hours"),
            SettingsOption(value: 240, title: "4 hours")
        ]
    }

    public var localFolderText: String {
        settings.localPath ?? text.notSet
    }

    public var modelGroups: [ModelGroup] {
        [
            ModelGroup(
                id: "latest",
                title: text.modelsLatest,
                choices: ModelChoice.latest
            ),
            ModelGroup(
                id: "pinned",
                title: text.modelsPinned,
                choices: ModelChoice.pinned
            )
        ]
    }

    public func effort(for role: AgentRole) -> EffortLevel {
        settings.effort(for: role)
    }

    public func setEffort(_ effort: EffortLevel, for role: AgentRole) {
        var efforts = settings.efforts ?? [:]
        efforts[role] = effort
        settings.efforts = efforts
    }

    public func save() async {}
    public func detectCommands() async {}
    public func deleteMemory() {}
    public func revealMemory() -> URL { memoryURL }
    public func chooseFolder() { isFolderPickerPresented = true }
    public func setLocalFolder(_ url: URL) async {}
    public func folderPickerFailed(_ error: any Error) {}
}
