import Foundation
import Testing
@testable import ProjectManager

@MainActor
struct AppPathsTests {
    private let root = URL(
        filePath: "/tmp/pm-root",
        directoryHint: .isDirectory
    )

    @Test func worktreeSplitsOwnerAndName() {
        let url = AppPaths(root: root).worktree(for: "a/b", issue: 7)
        #expect(url.path == "/tmp/pm-root/worktrees/a/b/7")
    }

    @Test func otherPathsLiveUnderRoot() {
        let paths = AppPaths(root: root)
        #expect(paths.settings.path == "/tmp/pm-root/settings.json")
        #expect(paths.clone(for: "a/b").path == "/tmp/pm-root/repos/a/b")
        #expect(paths.memory(for: "a/b").path == "/tmp/pm-root/memory/a/b")
        #expect(paths.runner(for: "a/b").path == "/tmp/pm-root/runner/a/b")
    }
}
