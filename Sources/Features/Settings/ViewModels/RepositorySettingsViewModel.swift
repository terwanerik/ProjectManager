import Foundation
import Observation
import OSLog

public struct RepositorySettingsText {
    public var models = String(
        localized: "Settings.Repository.Models",
        defaultValue: "Models"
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
    public var workflowApproval = String(
        localized: "Settings.Repository.WorkflowApproval",
        defaultValue: "Ask before workflow changes"
    )
    public var autoPublish = String(
        localized: "Settings.Repository.AutoPublish",
        defaultValue: "Publish pull requests automatically"
    )
    public var runner = String(
        localized: "Settings.Repository.Runner",
        defaultValue: "Run workflows on this Mac"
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
    var timeLimitOptions: [SettingsOption] { get }
    var attemptRange: ClosedRange<Int> { get }
    var allowsListedOnly: Bool { get set }
    var allowedUsersText: String { get set }
    var memoryURL: URL { get }
    var isConfirmingMemoryDelete: Bool { get set }
    var errorMessage: String? { get set }
    func save() async
    func deleteMemory()
}

@Observable
public final class DefaultRepositorySettingsViewModel:
    RepositorySettingsViewModel
{
    private let workspace: Workspace
    private let repository: Repository
    private let store: any SettingsStore
    private let paths: AppPaths
    @ObservationIgnored private let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "App",
        category: "RepositorySettings"
    )

    public var allowedUsersText: String
    public var isConfirmingMemoryDelete = false
    public var errorMessage: String?

    public let text = RepositorySettingsText.standard
    public let attemptRange = 1...5
    public let pollOptions: [SettingsOption] = [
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
        )
    ]

    public init(
        workspace: Workspace,
        repository: Repository,
        settingsStore: any SettingsStore,
        paths: AppPaths
    ) {
        self.workspace = workspace
        self.repository = repository
        self.store = settingsStore
        self.paths = paths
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

    public func save() async {
        if allowsListedOnly { settings.allowedUsers = .list(parsedUsers) }
        do {
            try await store.save(workspace.settings)
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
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
    public var isConfirmingMemoryDelete = false
    public var errorMessage: String?
    public let title = "Settings"
    public let subtitle: String
    public let text = RepositorySettingsText.standard
    public let attemptRange = 1...5
    public let memoryURL = URL(filePath: "/tmp/memory")
    public let pollOptions: [SettingsOption]
    public let timeLimitOptions: [SettingsOption]

    public init(
        settings: RepositorySettings,
        subtitle: String = "terwanerik/TabBook"
    ) {
        self.settings = settings
        self.subtitle = subtitle
        pollOptions = [
            SettingsOption(value: 60, title: "1 minute"),
            SettingsOption(value: 300, title: "5 minutes"),
            SettingsOption(value: 900, title: "15 minutes")
        ]
        timeLimitOptions = [
            SettingsOption(value: 30, title: "30 minutes"),
            SettingsOption(value: 60, title: "1 hour"),
            SettingsOption(value: 120, title: "2 hours")
        ]
    }

    public func save() async {}
    public func deleteMemory() {}
}
