import Foundation
import Testing
@testable import ProjectManager

struct WorkflowChangeGuardTests {
    @Test(arguments: [
        ".github/workflows/pm-build.yml",
        "scripts/release.py",
        "tools/run.sh",
        "Config/Debug.xcconfig",
        "Makefile",
        "Sub/Makefile",
        "Package.swift",
        "Sub/Package.swift",
        ".github/CODEOWNERS",
        "ci_scripts/ci_post_clone.sh",
        "App/scripts/x.py",
        "docs/scripts/notes.md",
        ".githooks/pre-commit",
        "App/.githooks/pre-commit",
        "Gemfile",
        "ios/Podfile",
        "fastlane/Fastfile",
        "web/package.json",
        "Brewfile",
        "Mintfile",
        "A.xcodeproj/project.pbxproj",
        "A.xcodeproj/project.xcproj",
        ".github/<more files than listed>",
    ])
    func requiresApproval(path: String) {
        #expect(WorkflowChangeGuard.requiresApproval(["README.md", path]))
    }

    @Test(arguments: [
        "Sources/App.swift",
        "README.md",
        "docs/notes/scripts.md",
        "Sources/NotMakefile",
    ])
    func allowsOrdinaryFiles(path: String) {
        #expect(!WorkflowChangeGuard.requiresApproval([path]))
    }

    @Test func emptyDoesNotRequireApproval() {
        #expect(!WorkflowChangeGuard.requiresApproval([]))
    }
}
