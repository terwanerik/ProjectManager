import Foundation
import Observation

public struct AppSettingsText {
    public var general = String(
        localized: "Settings.App.General",
        defaultValue: "General"
    )
    public var github = String(
        localized: "Settings.App.GitHub",
        defaultValue: "GitHub"
    )
    public var claude = String(
        localized: "Settings.App.Claude",
        defaultValue: "Claude"
    )
    public var rex = String(
        localized: "Settings.App.Rex",
        defaultValue: "Rex"
    )
    public var account = String(
        localized: "Settings.App.Account",
        defaultValue: "Account"
    )
    public var notifications = String(
        localized: "Settings.App.Notifications",
        defaultValue: "Show notifications"
    )
    public var launchAtLogin = String(
        localized: "Settings.App.LaunchAtLogin",
        defaultValue: "Open at login"
    )
    public var cooldown = String(
        localized: "Settings.App.Cooldown",
        defaultValue: "Rest after a successful run"
    )
    public var claudePath = String(
        localized: "Settings.App.ClaudePath",
        defaultValue: "Claude Code path"
    )
    public var claudePathPlaceholder = String(
        localized: "Settings.App.ClaudePathPlaceholder",
        defaultValue: "Find automatically"
    )
    public var rexEnabled = String(
        localized: "Settings.App.RexEnabled",
        defaultValue: "Use Rex for the coordinator"
    )
    public var rexStatus = String(
        localized: "Settings.App.RexStatus",
        defaultValue: "Status"
    )

    public var autoUpdate = String(
        localized: "Settings.General.AutoUpdate",
        defaultValue: "Check for updates automatically"
    )

    public static let standard = AppSettingsText()

    public init() {}
}

@MainActor
public protocol AppSettingsViewModel: AnyObject, Observable {
    var text: AppSettingsText { get }
    var accountText: String { get }
    var isSignedIn: Bool { get }
    var rexStatusText: String { get }
    var claudePath: String { get set }
    var rexEnabled: Bool { get set }
    var notificationsEnabled: Bool { get set }
    var launchAtLogin: Bool { get set }
    var automaticallyChecksForUpdates: Bool { get set }
    var cooldownSeconds: Int { get set }
    var cooldownOptions: [SettingsOption] { get }
    var errorMessage: String? { get set }
    func refresh() async
    func save() async
}

@Observable
public final class DefaultAppSettingsViewModel: AppSettingsViewModel {
    private let workspace: Workspace
    private let store: any SettingsStore
    private let coordinator: any CoordinatorService
    private let updates: any UpdateService
    private var rexAvailable: Bool?

    public var errorMessage: String?
    public let text = AppSettingsText.standard

    public init(
        workspace: Workspace,
        settingsStore: any SettingsStore,
        coordinator: any CoordinatorService,
        updates: any UpdateService
    ) {
        self.workspace = workspace
        self.store = settingsStore
        self.coordinator = coordinator
        self.updates = updates
    }

    public var isSignedIn: Bool { workspace.account != nil }

    public var accountText: String {
        if let account = workspace.account {
            return String(
                localized: "Settings.App.SignedIn",
                defaultValue: "Signed in with gh as \(account)"
            )
        }
        return String(
            localized: "Settings.App.SignedOut",
            defaultValue: "Run gh auth login in Terminal"
        )
    }

    public var rexStatusText: String {
        switch rexAvailable {
        case nil:
            String(
                localized: "Settings.App.RexChecking",
                defaultValue: "Checking"
            )
        case true?:
            String(
                localized: "Settings.App.RexAvailable",
                defaultValue: "Rex is running"
            )
        case false?:
            String(
                localized: "Settings.App.RexUnavailable",
                defaultValue: "Rex is not running"
            )
        }
    }

    public var claudePath: String {
        get { workspace.settings.claudePath }
        set { workspace.settings.claudePath = newValue }
    }

    public var rexEnabled: Bool {
        get { workspace.settings.rexEnabled }
        set { workspace.settings.rexEnabled = newValue }
    }

    public var notificationsEnabled: Bool {
        get { workspace.settings.notificationsEnabled }
        set { workspace.settings.notificationsEnabled = newValue }
    }

    public var launchAtLogin: Bool {
        get { workspace.settings.launchAtLogin }
        set { workspace.settings.launchAtLogin = newValue }
    }

    public var automaticallyChecksForUpdates: Bool {
        get { updates.automaticallyChecks }
        set { updates.automaticallyChecks = newValue }
    }

    public var cooldownSeconds: Int {
        get { workspace.settings.cooldownSeconds }
        set { workspace.settings.cooldownSeconds = newValue }
    }

    public let cooldownOptions = SettingsOption.cooldowns

    public func refresh() async {
        rexAvailable = await coordinator.isAvailable()
    }

    public func save() async {
        do {
            try await store.save(workspace.settings)
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

@Observable
public final class MockAppSettingsViewModel: AppSettingsViewModel {
    public var claudePath: String
    public var rexEnabled: Bool
    public var notificationsEnabled: Bool
    public var launchAtLogin: Bool
    public var automaticallyChecksForUpdates = true
    public var cooldownSeconds = 300
    public let cooldownOptions = SettingsOption.cooldowns
    public var errorMessage: String?
    public let text = AppSettingsText.standard
    public let accountText: String
    public let isSignedIn: Bool
    public let rexStatusText: String

    public init(
        signedIn: Bool = true,
        claudePath: String = "",
        rexRunning: Bool = true
    ) {
        isSignedIn = signedIn
        accountText = signedIn
            ? "Signed in with gh as terwanerik"
            : "Run gh auth login in Terminal"
        rexStatusText = rexRunning ? "Rex is running" : "Rex is not running"
        self.claudePath = claudePath
        rexEnabled = true
        notificationsEnabled = true
        launchAtLogin = true
    }

    public func refresh() async {}
    public func save() async {}
}

extension SettingsOption {
    public static let cooldowns: [SettingsOption] = [
        SettingsOption(
            value: 0,
            title: String(
                localized: "Settings.App.Cooldown.None",
                defaultValue: "No rest"
            )
        ),
        SettingsOption(
            value: 60,
            title: String(
                localized: "Settings.App.Cooldown.1",
                defaultValue: "1 minute"
            )
        ),
        SettingsOption(
            value: 300,
            title: String(
                localized: "Settings.App.Cooldown.5",
                defaultValue: "5 minutes"
            )
        ),
        SettingsOption(
            value: 900,
            title: String(
                localized: "Settings.App.Cooldown.15",
                defaultValue: "15 minutes"
            )
        ),
        SettingsOption(
            value: 1800,
            title: String(
                localized: "Settings.App.Cooldown.30",
                defaultValue: "30 minutes"
            )
        )
    ]
}
