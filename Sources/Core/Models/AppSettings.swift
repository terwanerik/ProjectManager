import Foundation

nonisolated public struct AppSettings: Sendable, Hashable, Codable {
    public var claudePath: String = ""
    public var rexEnabled: Bool = true
    public var notificationsEnabled: Bool = true
    public var launchAtLogin: Bool = true
    public var repositories: [RepositorySettings] = []
    public var hasCompletedSetup: Bool = false
    /// Seconds a repository rests after a successful agent run.
    public var cooldownSeconds: Int = 0
    /// No agent starts while Claude usage is at or above this percent.
    public var usageLimitPercent: Int = 80
    /// Nil when no override is active; `Date.distantFuture` when active
    /// and the reset date is unknown.
    public var usageOverrideUntil: Date?
    /// The highest usage percent when the override began; used to expire
    /// it when no reset date is known.
    public var usageOverrideStartPercent: Int?

    public init(
        claudePath: String = "",
        rexEnabled: Bool = true,
        notificationsEnabled: Bool = true,
        launchAtLogin: Bool = true,
        repositories: [RepositorySettings] = [],
        hasCompletedSetup: Bool = false,
        cooldownSeconds: Int = 0,
        usageLimitPercent: Int = 80,
        usageOverrideUntil: Date? = nil,
        usageOverrideStartPercent: Int? = nil
    ) {
        self.claudePath = claudePath
        self.rexEnabled = rexEnabled
        self.notificationsEnabled = notificationsEnabled
        self.launchAtLogin = launchAtLogin
        self.repositories = repositories
        self.hasCompletedSetup = hasCompletedSetup
        self.cooldownSeconds = cooldownSeconds
        self.usageLimitPercent = usageLimitPercent
        self.usageOverrideUntil = usageOverrideUntil
        self.usageOverrideStartPercent = usageOverrideStartPercent
    }

    /// Older files lack `hasCompletedSetup`, `cooldownSeconds` and the
    /// usage fields.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        claudePath = try c.decode(String.self, forKey: .claudePath)
        rexEnabled = try c.decode(Bool.self, forKey: .rexEnabled)
        notificationsEnabled = try c.decode(
            Bool.self,
            forKey: .notificationsEnabled
        )
        launchAtLogin = try c.decode(Bool.self, forKey: .launchAtLogin)
        repositories = try c.decode(
            [RepositorySettings].self,
            forKey: .repositories
        )
        hasCompletedSetup = try c.decodeIfPresent(
            Bool.self,
            forKey: .hasCompletedSetup
        ) ?? false
        cooldownSeconds = try c.decodeIfPresent(
            Int.self,
            forKey: .cooldownSeconds
        ) ?? 0
        usageLimitPercent = try c.decodeIfPresent(
            Int.self,
            forKey: .usageLimitPercent
        ) ?? 80
        usageOverrideUntil = try c.decodeIfPresent(
            Date.self,
            forKey: .usageOverrideUntil
        )
        usageOverrideStartPercent = try c.decodeIfPresent(
            Int.self,
            forKey: .usageOverrideStartPercent
        )
    }

    public static let defaults = AppSettings()

    public func settings(for repositoryID: String) -> RepositorySettings {
        repositories.first { $0.repositoryID == repositoryID }
            ?? .defaults(for: repositoryID)
    }
}
