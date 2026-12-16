import Foundation

extension DemoData {
    public static func coordinator() -> [String: [CoordinatorMessage]] {
        let messages: [(MessageAuthor, String)] = [
            (.you, "Run tests only when the build passes, and use Haiku "
                + "for comments."),
            (.coordinator, "Comments already use Haiku 5.5. Test starts on "
                + "every push today. This is the change for TabBook:"),
            (.tool, "- test.after: push\n+ test.after: build-passed"),
            (.you, "What is waiting on me?"),
            (.coordinator, "One question on #142 about the tempo format, "
                + "and pull request #59 is ready for your review.")
        ]
        return [
            tabBook.id: messages.enumerated().map { index, message in
                CoordinatorMessage(
                    id: "tabbook-\(index)",
                    author: message.0,
                    text: message.1,
                    date: ago(minutes: Double(30 - index * 5))
                )
            }
        ]
    }
}
