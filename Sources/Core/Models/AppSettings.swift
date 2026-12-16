nonisolated public struct AppSettings: Sendable, Hashable, Codable {
    public var claudePath: String = ""
    public var rexEnabled: Bool = true
    public var notificationsEnabled: Bool = true
    public var launchAtLogin: Bool = true
    public var repositories: [RepositorySettings] = []

    public init(
        claudePath: String = "",
        rexEnabled: Bool = true,
        notificationsEnabled: Bool = true,
        launchAtLogin: Bool = true,
        repositories: [RepositorySettings] = []
    ) {
        self.claudePath = claudePath
        self.rexEnabled = rexEnabled
        self.notificationsEnabled = notificationsEnabled
        self.launchAtLogin = launchAtLogin
        self.repositories = repositories
    }

    public static let defaults = AppSettings()

    public func settings(for repositoryID: String) -> RepositorySettings {
        repositories.first { $0.repositoryID == repositoryID }
            ?? .defaults(for: repositoryID)
    }
}
