import Foundation
import Testing
@testable import ProjectManager

struct ProcessedCommentStoreTests {
    private let url = FileManager.default.temporaryDirectory
        .appending(path: "\(UUID().uuidString).json")

    private func remove() {
        do {
            try FileManager.default.removeItem(at: url)
        } catch {
            Testing.Issue.record(error)
        }
    }

    @Test func cleanedPullRequestsRoundTrip() async {
        defer { remove() }
        await ProcessedCommentStore(url: url).save(
            [1],
            seededRepositories: ["o/r"],
            cleaned: ["o/r#5"]
        )
        let stored = await ProcessedCommentStore(url: url).load()
        #expect(stored?.comments == [1])
        #expect(stored?.cleaned == ["o/r#5"])
    }

    @Test(arguments: [
        #"{"processed":[1],"seeded":["o/r"]}"#,
        "[1]"
    ])
    func olderFilesStillLoad(json: String) async throws {
        defer { remove() }
        try Data(json.utf8).write(to: url)
        let stored = await ProcessedCommentStore(url: url).load()
        #expect(stored?.comments == [1])
        #expect(stored?.cleaned == [])
    }
}
