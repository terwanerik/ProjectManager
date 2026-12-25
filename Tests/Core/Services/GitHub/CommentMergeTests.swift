import Foundation
import Testing
@testable import ProjectManager

struct CommentMergeTests {
    private func comment(
        _ id: Int,
        at time: TimeInterval,
        body: String = "b"
    ) -> ProjectManager.Comment {
        ProjectManager.Comment(
            id: id,
            issueNumber: 1,
            author: "me",
            body: body,
            createdAt: Date(timeIntervalSince1970: time)
        )
    }

    @Test func dedupesByIDAndFetchedWins() {
        let result = CommentMerge.merge(
            local: [comment(1, at: 10, body: "local")],
            fetched: [comment(1, at: 10, body: "fetched")]
        )
        #expect(result.comments.map(\.body) == ["fetched"])
        #expect(!result.hasPending)
    }

    @Test func ordersByCreatedAt() {
        let result = CommentMerge.merge(
            local: [],
            fetched: [comment(2, at: 20), comment(1, at: 10)]
        )
        #expect(result.comments.map(\.id) == [1, 2])
    }

    @Test func keepsNewerLocalCommentAsPending() {
        let result = CommentMerge.merge(
            local: [comment(1, at: 10), comment(2, at: 20)],
            fetched: [comment(1, at: 10)]
        )
        #expect(result.comments.map(\.id) == [1, 2])
        #expect(result.hasPending)
    }

    @Test func dropsOlderLocalCommentMissingFromFetch() {
        let result = CommentMerge.merge(
            local: [comment(1, at: 5)],
            fetched: [comment(2, at: 10)]
        )
        #expect(result.comments.map(\.id) == [2])
        #expect(!result.hasPending)
    }

    @Test func emptyFetchKeepsAllLocal() {
        let local = [comment(1, at: 5), comment(2, at: 6)]
        let result = CommentMerge.merge(local: local, fetched: [])
        #expect(result.comments == local)
        #expect(result.hasPending)
        let none = CommentMerge.merge(local: [], fetched: [])
        #expect(none.comments.isEmpty)
        #expect(!none.hasPending)
    }
}
