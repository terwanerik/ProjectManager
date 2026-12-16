import Foundation
import Testing
@testable import ProjectManager

@MainActor
struct MockNotificationServiceTests {
    @Test func recordsBadgeAndAuthorization() async {
        let service = MockNotificationService(isAuthorized: false)
        #expect(await service.requestAuthorization() == false)
        await service.setBadge(3)
        #expect(await service.badge == 3)
        #expect(
            await service.calls == ["requestAuthorization", "setBadge 3"]
        )
    }
}
