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
    ])
    func requiresApproval(path: String) {
        #expect(WorkflowChangeGuard.requiresApproval(["README.md", path]))
    }

    @Test(arguments: [
        "Sources/App.swift",
        "README.md",
        "docs/scripts/notes.md",
        "Sources/NotMakefile",
    ])
    func allowsOrdinaryFiles(path: String) {
        #expect(!WorkflowChangeGuard.requiresApproval([path]))
    }

    @Test func emptyDoesNotRequireApproval() {
        #expect(!WorkflowChangeGuard.requiresApproval([]))
    }
}
