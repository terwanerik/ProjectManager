import Testing
@testable import ProjectManager

struct AnalysisBlockingTests {
    private func body(_ blocking: String) -> String {
        "Text\n\n## Analysis\n**Plan** x\n\(blocking)\n"
    }

    @Test func noneIsUnblocked() {
        #expect(AnalysisBlocking.isUnblocked(body: body("**Blocking:** none")))
    }

    @Test func questionIsBlocked() {
        #expect(
            !AnalysisBlocking.isUnblocked(body: body("**Blocking:** Which?"))
        )
    }

    @Test func missingAnalysisIsBlocked() {
        #expect(!AnalysisBlocking.isUnblocked(body: "**Blocking:** none"))
    }

    @Test func lastBlockingLineWins() {
        let text = "## Analysis\n**Blocking:** Which?\n**Blocking:** none"
        #expect(AnalysisBlocking.isUnblocked(body: text))
        let reversed = "## Analysis\n**Blocking:** none\n**Blocking:** Which?"
        #expect(!AnalysisBlocking.isUnblocked(body: reversed))
    }

    @Test func caseAndWhitespaceAreIgnored() {
        #expect(
            AnalysisBlocking.isUnblocked(body: body("  **Blocking:**   None. "))
        )
        #expect(
            AnalysisBlocking.isUnblocked(body: body("**blocking:** NONE"))
        )
    }

    @Test func otherSectionsAreIgnored() {
        let text = "## Analysis\n**Blocking:** Which?\n## Notes\n**Blocking:** none"
        #expect(!AnalysisBlocking.isUnblocked(body: text))
    }
}
