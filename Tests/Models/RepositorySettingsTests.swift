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
        #expect(!settings.isPaused)
    }

    @Test func defaultModelsFollowTheTable() {
        let settings = RepositorySettings.defaults(for: "a/b")
        #expect(settings.model(for: .coordinator) == .opus)
        #expect(settings.model(for: .triage) == .opus)
        #expect(settings.model(for: .comment) == .opus)
        #expect(settings.model(for: .test) == .haiku)
        #expect(settings.model(for: .build) == .haiku)
        #expect(settings.model(for: .code) == .sonnet)
    }

    @Test func missingModelFallsBackToRoleDefault() {
        var settings = RepositorySettings.defaults(for: "a/b")
        settings.models = [:]
        #expect(settings.model(for: .code) == .sonnet)
    }

    /// Settings as an older version saved them: the model names are the
    /// bare family names.
    private func decode(
        models: [String: String]
    ) throws -> RepositorySettings {
        var object = try #require(
            JSONSerialization.jsonObject(
                with: JSONEncoder().encode(
                    RepositorySettings.defaults(for: "o/r")
                )
            ) as? [String: Any]
        )
        object["models"] = models
        return try JSONDecoder().decode(
            RepositorySettings.self,
            from: JSONSerialization.data(withJSONObject: object)
        )
    }

    @Test func legacyModelNamesStillDecode() throws {
        let decoded = try decode(models: [
            "coordinator": "opus",
            "code": "sonnet",
            "build": "haiku"
        ])
        #expect(decoded.model(for: .coordinator) == .opus)
        #expect(decoded.model(for: .code) == .sonnet)
        #expect(decoded.model(for: .build) == .haiku)
    }

    @Test func rolesWithoutAnEntryUseTheirLatestDefault() throws {
        let decoded = try decode(models: ["code": "sonnet"])
        #expect(decoded.model(for: .triage) == AgentRole.triage.defaultModel)
        #expect(decoded.model(for: .test) == AgentRole.test.defaultModel)
        #expect(decoded.model(for: .triage).isLatest)
        #expect(decoded.model(for: .test).isLatest)
    }

    @Test func everyDefaultModelIsALatestAlias() {
        for role in AgentRole.allCases {
            #expect(role.defaultModel.isLatest)
        }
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

    @Test func oldSettingsFilesWithRemovedKeysStillDecode() throws {
        var original = RepositorySettings.defaults(for: "a/b")
        original.buildCommand = "make"
        let data = try JSONEncoder().encode(original)
        var object = try #require(
            JSONSerialization.jsonObject(with: data) as? [String: Any]
        )
        object["requireWorkflowApproval"] = true
        object["autoPublish"] = true
        object["runnerEnabled"] = false
        object["approvedChanges"] = ["5@sha"]
        object["publishCommand"] = "make ship"
        let old = try JSONSerialization.data(withJSONObject: object)
        let decoded = try JSONDecoder().decode(
            RepositorySettings.self,
            from: old
        )
        #expect(decoded == original)
    }

    @Test func roleDefaultModels() {
        #expect(AgentRole.coordinator.defaultModel == .opus)
        #expect(AgentRole.triage.defaultModel == .opus)
        #expect(AgentRole.comment.defaultModel == .opus)
        #expect(AgentRole.code.defaultModel == .sonnet)
        #expect(AgentRole.build.defaultModel == .haiku)
        #expect(AgentRole.test.defaultModel == .haiku)
    }

    @Test func everyRoleDefaultsToMediumEffort() {
        let settings = RepositorySettings.defaults(for: "a/b")
        for role in AgentRole.allCases {
            #expect(settings.effort(for: role) == .medium)
        }
    }

    @Test func settingsWithoutEffortsStillDecode() throws {
        let data = try JSONEncoder().encode(
            RepositorySettings.defaults(for: "o/r")
        )
        let object = try #require(
            JSONSerialization.jsonObject(with: data) as? [String: Any]
        )
        #expect(object["efforts"] == nil)
        let decoded = try JSONDecoder().decode(
            RepositorySettings.self,
            from: data
        )
        #expect(decoded.efforts == nil)
        #expect(decoded.effort(for: .code) == .medium)
    }

    @Test func chosenEffortSurvivesARoundTrip() throws {
        var settings = RepositorySettings.defaults(for: "o/r")
        settings.efforts = [.code: .xhigh]
        let decoded = try JSONDecoder().decode(
            RepositorySettings.self,
            from: JSONEncoder().encode(settings)
        )
        #expect(decoded.effort(for: .code) == .xhigh)
        #expect(decoded.effort(for: .triage) == .medium)
    }
}
