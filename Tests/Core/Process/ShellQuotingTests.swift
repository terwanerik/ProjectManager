import Testing
@testable import ProjectManager

struct ShellQuotingTests {
    @Test func quotesSpaces() {
        #expect(ShellQuoting.quoted("a b") == "'a b'")
    }

    @Test func escapesSingleQuotes() {
        #expect(ShellQuoting.quoted("it's") == "'it'\\''s'")
    }
}
