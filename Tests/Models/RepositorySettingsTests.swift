import Foundation
import Testing
@testable import ProjectManager

@MainActor
struct RepositorySettingsTests {
    @Test func defaultsMatchTheContract() {
        let settings = RepositorySettings.defaults(for: "a/b")
        #expect(settings.repositoryID == "a/b")
        #expect(settings.pollInterval == 300)
        #expect(settings.attemptLimit == 3)
        #expect(settings.timeLimitMinutes == 240)
        #expect(settings.allowedUsers == .collaborators)
        #expect(settings.requireWorkflowApproval)
        #expect(!settings.autoPublish)
        #expect(settings.runnerEnabled)
        #expect(!settings.isPaused)
    }

    @Test func defaultModelsFollowTheTable() {
        let settings = RepositorySettings.defaults(for: "a/b")
        #expect(settings.model(for: .coordinator) == .sonnet)
        #expect(settings.model(for: .triage) == .sonnet)
        #expect(settings.model(for: .test) == .sonnet)
        #expect(settings.model(for: .comment) == .haiku)
        #expect(settings.model(for: .build) == .haiku)
        #expect(settings.model(for: .code) == .opus)
    }

    @Test func missingModelFallsBackToRoleDefault() {
        var settings = RepositorySettings.defaults(for: "a/b")
        settings.models = [:]
        #expect(settings.model(for: .code) == .opus)
    }

    @Test func appSettingsFallBackToDefaults() {
        var app = AppSettings.defaults
        #expect(app.settings(for: "x/y").repositoryID == "x/y")
        var custom = RepositorySettings.defaults(for: "x/y")
        custom.attemptLimit = 5
        app.repositories = [custom]
        #expect(app.settings(for: "x/y").attemptLimit == 5)
    }

    @Test func settingsRoundTripThroughJSON() throws {
        let original = RepositorySettings.defaults(for: "a/b")
        let data = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(
            RepositorySettings.self,
            from: data
        )
        #expect(decoded == original)
    }
}
