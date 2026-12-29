import Foundation

extension DemoData {
    public static func coordinator() -> [String: [CoordinatorMessage]] {
        let messages: [(MessageAuthor, String)] = [
            (.you, "Run tests only when the build passes, and use Haiku "
                + "for comments."),
            (.coordinator, "Comments already use Haiku (latest). Test starts "
                + "on every push today. This is the change for Fieldnote:"),
            (.tool, "- test.after: push\n+ test.after: build-passed"),
            (.you, "What is waiting on me?"),
            (.coordinator, """
                Two things are waiting on you:

                - One question on #142 about the note format
                - Pull request #59 is ready for your review

                To try it locally, check out the branch with `gh`:

                ```
                gh pr checkout 59
                xcodebuild -scheme Fieldnote test
                ```
                """)
        ]
        return [
            fieldnote.id: messages.enumerated().map { index, message in
                CoordinatorMessage(
                    id: "fieldnote-\(index)",
                    author: message.0,
                    text: message.1,
                    date: ago(minutes: Double(30 - index * 5))
                )
            }
        ]
    }
}
