import Testing
@testable import ProjectManager

struct DiffLineKindTests {
    @Test func kindFollowsTheFirstCharacter() {
        #expect(DiffLineKind(line: "+ a") == .added)
        #expect(DiffLineKind(line: "- b") == .removed)
        #expect(DiffLineKind(line: "  c") == .unchanged)
        #expect(DiffLineKind(line: "") == .unchanged)
    }
}
