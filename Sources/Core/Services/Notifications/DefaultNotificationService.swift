import Foundation
import OSLog
import UserNotifications

public actor DefaultNotificationService: NotificationService {
    private let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "App",
        category: "NotificationService"
    )
    private let center: UNUserNotificationCenter

    public init(center: UNUserNotificationCenter = .current()) {
        self.center = center
    }

    public func requestAuthorization() async -> Bool {
        do {
            return try await center.requestAuthorization(
                options: [.alert, .badge, .sound]
            )
        } catch {
            logger.error(
                "Authorization failed: \(error.localizedDescription)"
            )
            return false
        }
    }

    public func notify(
        blockedIssue: Issue,
        repositoryID: String,
        repositoryName: String
    ) async {
        let content = UNMutableNotificationContent()
        content.title = String(
            localized: "Notification.Blocked.Title",
            defaultValue:
                "#\(blockedIssue.number) is blocked · \(repositoryName)"
        )
        content.body = blockedIssue.title
        content.sound = .default
        content.userInfo = [
            "repositoryID": repositoryID,
            "issueNumber": blockedIssue.number
        ]
        let request = UNNotificationRequest(
            identifier: "blocked-\(repositoryID)-\(blockedIssue.number)",
            content: content,
            trigger: nil
        )
        do {
            try await center.add(request)
        } catch {
            logger.error("Notify failed: \(error.localizedDescription)")
        }
    }

    public func setBadge(_ count: Int) async {
        do {
            try await center.setBadgeCount(max(count, 0))
        } catch {
            logger.error("Badge failed: \(error.localizedDescription)")
        }
    }
}
