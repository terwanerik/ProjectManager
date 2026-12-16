import Foundation
import Testing
@testable import ProjectManager

struct SandboxSettingsTests {
    private let worktree = URL(filePath: "/tmp/pm/worktrees/o/n/7")
    private let script = URL(filePath: "/tmp/pm/agent-path-guard.sh")

    private func settings(
        buildScript: String? = nil,
        extra: [URL] = [],
        sockets: [String] = [],
        userFolders: [String] = ["/var/folders/t"]
    ) throws -> [String: Any] {
        let data = try SandboxSettings().data(
            worktree: worktree,
            guardScript: script,
            buildScript: buildScript,
            extraFolders: extra,
            unixSockets: sockets,
            userFolders: userFolders
        )
        let object = try JSONSerialization.jsonObject(with: data)
        return try #require(object as? [String: Any])
    }

    @Test func excludesTheBuildScriptFromTheSandboxWhenGiven() throws {
        let wrapper = "/tmp/pm/bin/agent-xcodebuild.sh"
        let sandbox = try #require(
            try settings(buildScript: wrapper)["sandbox"] as? [String: Any]
        )
        let excluded = try #require(sandbox["excludedCommands"] as? [String])
        #expect(excluded.contains(wrapper))
        #expect(excluded.contains(wrapper + " *"))
        let permissions = try #require(
            try settings(buildScript: wrapper)["permissions"]
                as? [String: Any]
        )
        let deny = try #require(permissions["deny"] as? [String])
        #expect(deny.contains("Bash(xcodebuild*)"))
    }

    @Test func hasNoExcludedCommandsWithoutABuildScript() throws {
        let sandbox = try #require(
            try settings()["sandbox"] as? [String: Any]
        )
        #expect(sandbox["excludedCommands"] == nil)
    }

    @Test func containsEveryDenyRule() throws {
        let permissions = try #require(
            try settings()["permissions"] as? [String: Any]
        )
        let deny = try #require(permissions["deny"] as? [String])
        #expect(deny == SandboxSettings.denyRules)
        #expect(
            permissions["allow"] as? [String] == SandboxSettings.allowRules
        )
        for rule in [
            "Bash(gh pr merge*)", "Bash(gh issue close*)",
            "Bash(gh issue edit* --add-assignee*)",
            "Bash(gh pr edit* --add-assignee*)", "Bash(gh api*merge*)",
            "Bash(git push --force*)", "Bash(xcodebuild*)",
            "Bash(open *)", "Bash(osascript *)",
            "Bash(gh pr close*)", "Bash(gh issue reopen*)", "Bash(gh api*)",
            "Bash(gh *--assignee*)", "Bash(gh *--add-assignee*)",
            "Bash(curl*)", "Bash(wget*)",
            "Bash(git push*:main*)", "Bash(git push*:master*)",
            "Bash(git push*origin main*)", "Bash(git push*origin master*)",
            "Bash(git push*:refs/heads/main*)",
            "Bash(git push*:refs/heads/master*)",
            "Bash(git push*--all*)", "Bash(git push* HEAD:*)",
            "Bash(git push*--mirror*)", "Bash(git push*--delete*)"
        ] {
            #expect(deny.contains(rule))
        }
        #expect(!deny.contains { $0.contains("push*main*") })
        #expect(!deny.contains { $0.contains("push*master*") })
    }

    @Test func containsThePathGuardHook() throws {
        let hooks = try #require(try settings()["hooks"] as? [String: Any])
        let pre = try #require(hooks["PreToolUse"] as? [[String: Any]])
        let entry = try #require(pre.first)
        #expect(entry["matcher"] as? String == SandboxSettings.guardedTools)
        let inner = try #require(entry["hooks"] as? [[String: Any]])
        let command = try #require(inner.first?["command"] as? String)
        #expect(command.contains(script.path))
        #expect(command.contains(worktree.path))
    }

    @Test func sandboxWritesOnlyCachesWorktreeAndExtras() throws {
        let extra = URL(filePath: "/tmp/pm/repos/o/n")
        let sandbox = try #require(
            try settings(extra: [extra])["sandbox"] as? [String: Any]
        )
        let files = try #require(sandbox["filesystem"] as? [String: Any])
        let write = try #require(files["allowWrite"] as? [String])
        #expect(write.contains(worktree.path))
        #expect(write.contains(extra.path))
        #expect(!write.contains("~/"))
        #expect(files["denyRead"] as? [String] == ["~/"])
        let network = try #require(sandbox["network"] as? [String: Any])
        #expect(network["strictAllowlist"] as? Bool == true)
    }

    @Test func allowsMachLookupSocketsAndUserFolders() throws {
        let folders = ["/var/folders/t", "/var/folders/c"]
        let sandbox = try #require(
            try settings(
                sockets: ["/run/agent.sock"],
                userFolders: folders
            )["sandbox"] as? [String: Any]
        )
        let network = try #require(sandbox["network"] as? [String: Any])
        #expect(network["allowMachLookup"] as? [String] == [
            "com.apple.CoreSimulator.*",
            "com.apple.trustd.agent",
            "com.apple.trustd"
        ])
        #expect(network["allowUnixSockets"] as? [String] == [
            "/run/agent.sock"
        ])
        let files = try #require(sandbox["filesystem"] as? [String: Any])
        let read = try #require(files["allowRead"] as? [String])
        let write = try #require(files["allowWrite"] as? [String])
        for folder in folders {
            #expect(read.contains(folder))
            #expect(write.contains(folder))
        }
    }

    @Test func deniesSpotlightAndGuardsLSP() throws {
        #expect(SandboxSettings.denyRules.contains("Bash(mdfind*)"))
        #expect(SandboxSettings.denyRules.contains("Bash(mdls*)"))
        #expect(SandboxSettings.guardedTools.contains("LSP"))
    }

    @Test func darwinUserFoldersHaveNoTrailingSlash() {
        let folders = SandboxSettings.darwinUserFolders()
        #expect(!folders.isEmpty)
        #expect(folders.allSatisfy { !$0.hasSuffix("/") })
    }

    @Test func writeCreatesTheFile() throws {
        let folder = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appending(path: "nested/settings.json")
        try SandboxSettings().write(
            to: file,
            worktree: worktree,
            guardScript: script
        )
        #expect(FileManager.default.fileExists(atPath: file.path))
    }
}
