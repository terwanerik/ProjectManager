public actor MockNotificationService: NotificationService {
    public var isAuthorized: Bool
    public private(set) var badge: Int = 0
    public private(set) var calls: [String] = []

    public init(isAuthorized: Bool = true) {
        self.isAuthorized = isAuthorized
    }

    public func setAuthorized(_ value: Bool) { isAuthorized = value }

    public func requestAuthorization() async -> Bool {
        calls.append("requestAuthorization")
        return isAuthorized
    }

    public func notify(
        blockedIssue: Issue,
        repositoryID: String,
        repositoryName: String
    ) async {
        calls.append("notify \(repositoryID)#\(blockedIssue.number)")
    }

    public func setBadge(_ count: Int) async {
        calls.append("setBadge \(count)")
        badge = count
    }
}
