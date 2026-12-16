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

    public func notify(question: Question, repositoryName: String) async {
        let content = UNMutableNotificationContent()
        content.title = String(
            localized: "Notification.Question.Title",
            defaultValue:
                "\(question.role.name) has a question · \(repositoryName)"
        )
        content.body = question.prompt
        content.sound = .default
        content.userInfo = [
            "repositoryID": question.repositoryID,
            "issueNumber": question.issueNumber
        ]
        let request = UNNotificationRequest(
            identifier: "question-\(question.repositoryID)-\(question.id)",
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
