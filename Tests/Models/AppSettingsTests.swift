import Foundation
import Testing
@testable import ProjectManager

struct AppSettingsTests {
    @Test func olderFilesDecodeWithUsageDefaults() throws {
        let data = try JSONEncoder().encode(
            AppSettings(
                usageLimitPercent: 50,
                usageOverrideUntil: Date(timeIntervalSince1970: 5),
                usageOverrideStartPercent: 60
            )
        )
        var json = try #require(
            try JSONSerialization.jsonObject(with: data) as? [String: Any]
        )
        json["usageLimitPercent"] = nil
        json["usageOverrideUntil"] = nil
        json["usageOverrideStartPercent"] = nil
        let old = try JSONSerialization.data(withJSONObject: json)
        let settings = try JSONDecoder().decode(AppSettings.self, from: old)
        #expect(settings.usageLimitPercent == 80)
        #expect(settings.usageOverrideUntil == nil)
        #expect(settings.usageOverrideStartPercent == nil)
    }

    @Test func usageFieldsRoundTrip() throws {
        let original = AppSettings(
            usageLimitPercent: 65,
            usageOverrideUntil: Date(timeIntervalSince1970: 1_000),
            usageOverrideStartPercent: 72
        )
        let data = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(AppSettings.self, from: data)
        #expect(decoded == original)
        #expect(decoded.usageLimitPercent == 65)
        #expect(decoded.usageOverrideStartPercent == 72)
    }
}
