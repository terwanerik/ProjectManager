nonisolated public struct AppSettings: Sendable, Hashable, Codable {
    public var claudePath: String = ""
    public var rexEnabled: Bool = true
    public var notificationsEnabled: Bool = true
    public var launchAtLogin: Bool = true
    public var repositories: [RepositorySettings] = []
    public var hasCompletedSetup: Bool = false
    /// Seconds a repository rests after a successful agent run.
    public var cooldownSeconds: Int = 0

    public init(
        claudePath: String = "",
        rexEnabled: Bool = true,
        notificationsEnabled: Bool = true,
        launchAtLogin: Bool = true,
        repositories: [RepositorySettings] = [],
        hasCompletedSetup: Bool = false,
        cooldownSeconds: Int = 0
    ) {
        self.claudePath = claudePath
        self.rexEnabled = rexEnabled
        self.notificationsEnabled = notificationsEnabled
        self.launchAtLogin = launchAtLogin
        self.repositories = repositories
        self.hasCompletedSetup = hasCompletedSetup
        self.cooldownSeconds = cooldownSeconds
    }

    /// Older files lack `hasCompletedSetup` and `cooldownSeconds`.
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
    }

    public static let defaults = AppSettings()

    public func settings(for repositoryID: String) -> RepositorySettings {
        repositories.first { $0.repositoryID == repositoryID }
            ?? .defaults(for: repositoryID)
    }
}
