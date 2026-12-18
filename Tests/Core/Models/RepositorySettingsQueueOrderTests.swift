import Foundation
import Testing
@testable import ProjectManager

struct RepositorySettingsQueueOrderTests {
    @Test func jsonWithoutQueueOrderDecodesToNil() throws {
        var object = try #require(
            JSONSerialization.jsonObject(
                with: JSONEncoder().encode(
                    RepositorySettings.defaults(for: "o/r")
                )
            ) as? [String: Any]
        )
        object["queueOrder"] = nil
        let data = try JSONSerialization.data(withJSONObject: object)
        let decoded = try JSONDecoder().decode(
            RepositorySettings.self,
            from: data
        )
        #expect(decoded.queueOrder == nil)
    }

    @Test func roundTripKeepsTheQueueOrder() throws {
        let settings = RepositorySettings(
            repositoryID: "o/r",
            queueOrder: [3, 1, 2]
        )
        let data = try JSONEncoder().encode(settings)
        let decoded = try JSONDecoder().decode(
            RepositorySettings.self,
            from: data
        )
        #expect(decoded.queueOrder == [3, 1, 2])
    }
}
