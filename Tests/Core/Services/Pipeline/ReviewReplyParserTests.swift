import Testing
@testable import ProjectManager

struct ReviewReplyParserTests {
    @Test func parsesTwoReplies() {
        let text = """
        Summary.
        PM-REPLY 10: Renamed it.
        PM-REPLY 11: Added a guard.
        """
        #expect(
            ReviewReplyParser.replies(in: text)
                == [10: "Renamed it.", 11: "Added a guard."]
        )
    }

    @Test func replyRunsOverSeveralLines() {
        let text = "PM-REPLY 10: First line.\nSecond line.\n\nPM-REPLY 11: B"
        #expect(
            ReviewReplyParser.replies(in: text)
                == [10: "First line.\nSecond line.", 11: "B"]
        )
    }

    @Test func malformedIdsAreIgnored() {
        let text = """
        PM-REPLY abc: x
        stray
        PM-REPLY 12 no colon
        PM-REPLY 7: ok
        """
        #expect(ReviewReplyParser.replies(in: text) == [7: "ok"])
    }
}
