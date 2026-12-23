import Foundation
import Testing
@testable import ProjectManager

struct SandboxSettingsTests {
    private func settings() throws -> [String: Any] {
        let data = try SandboxSettings().data()
        let object = try JSONSerialization.jsonObject(with: data)
        return try #require(object as? [String: Any])
    }

    @Test func hasOnlyPermissions() throws {
        let settings = try settings()
        #expect(settings.keys.sorted() == ["permissions"])
        #expect(settings["sandbox"] == nil)
        #expect(settings["hooks"] == nil)
    }

    @Test func allowsTheToolsAgentsNeed() throws {
        let permissions = try #require(
            try settings()["permissions"] as? [String: Any]
        )
        #expect(permissions["allow"] as? [String] == [
            "Bash", "Edit", "Write", "NotebookEdit", "WebFetch", "WebSearch",
            "mcp__claude-artifacts"
        ])
    }

    @Test func allowsCanvasButNotDeletingArtifacts() throws {
        let permissions = try #require(
            try settings()["permissions"] as? [String: Any]
        )
        let deny = try #require(permissions["deny"] as? [String])
        #expect(deny.contains("mcp__claude-artifacts__delete_artifact"))
    }

    @Test func addsTheScratchDirectories() throws {
        let permissions = try #require(
            try settings()["permissions"] as? [String: Any]
        )
        #expect(
            permissions["additionalDirectories"] as? [String]
                == ["~/.claude/jobs", "/tmp", "/private/tmp"]
        )
    }

    @Test func containsEveryDenyRule() throws {
        let permissions = try #require(
            try settings()["permissions"] as? [String: Any]
        )
        let deny = try #require(permissions["deny"] as? [String])
        #expect(deny == SandboxSettings.denyRules)
        for rule in [
            "Bash(gh pr merge*)", "Bash(gh issue close*)",
            "Bash(gh issue edit* --add-assignee*)",
            "Bash(gh pr edit* --add-assignee*)", "Bash(gh api*merge*)",
            "Bash(git push --force*)", "Bash(open *)",
            "Bash(osascript *)", "Bash(mdfind*)", "Bash(mdls*)",
            "Bash(gh pr close*)", "Bash(gh issue reopen*)", "Bash(gh api*)",
            "Bash(gh *--assignee*)", "Bash(gh *--add-assignee*)",
            "Bash(curl*)", "Bash(wget*)",
            "Bash(git push*:main*)", "Bash(git push*:master*)",
            "Bash(git push*origin main*)", "Bash(git push*origin master*)",
            "Bash(git push*:refs/heads/main*)",
            "Bash(git push*:refs/heads/master*)",
            "Bash(git push*--all*)", "Bash(git push*HEAD:main*)",
            "Bash(git push*HEAD:master*)",
            "Bash(git push*--mirror*)", "Bash(git push*--delete*)"
        ] {
            #expect(deny.contains(rule))
        }
        #expect(!deny.contains("Bash(git push* HEAD:*)"))
    }

    @Test func doesNotDenyXcodebuild() {
        let rules = SandboxSettings.denyRules
        #expect(!rules.contains { $0.contains("xcodebuild") })
    }

    @Test func writeCreatesTheFile() throws {
        let folder = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer {
            do {
                try FileManager.default.removeItem(at: folder)
            } catch {
                Issue.record("Cleanup failed: \(error)")
            }
        }
        let file = folder.appending(path: "nested/settings.json")
        try SandboxSettings().write(to: file)
        #expect(FileManager.default.fileExists(atPath: file.path))
    }
}
