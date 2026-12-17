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

    @Test func settingsFileSitsBesideTheWorktree() {
        let paths = AppPaths(root: root)
        let worktree = paths.worktree(for: "a/b", issue: 7)
        #expect(
            paths.settingsFile(forWorktree: worktree).path
                == "/tmp/pm-root/worktrees/a/b/7.settings.json"
        )
    }

    @Test func derivedDataDefaultsToAFolderUnderRoot() {
        #expect(
            AppPaths(root: root).derivedData.path
                == "/tmp/pm-root/DerivedData"
        )
    }

    @Test func standardPathsUseXcodesDerivedData() {
        #expect(
            AppPaths.standard.derivedData.path
                .hasSuffix("/Library/Developer/Xcode/DerivedData")
        )
    }

    @Test func otherPathsLiveUnderRoot() {
        let paths = AppPaths(root: root)
        #expect(paths.settings.path == "/tmp/pm-root/settings.json")
        #expect(paths.memory(for: "a/b").path == "/tmp/pm-root/memory/a/b")
    }
}
