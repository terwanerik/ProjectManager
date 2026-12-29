import Foundation
import Testing
@testable import ProjectManager

struct DefaultLogStoreTests {
    private func tempRoot() -> URL {
        FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
    }

    @Test func sessionFileEscapesSlashesDotsAndSpaces() {
        let id = UUID()
        let file = DefaultLogStore.sessionFile(
            root: URL(filePath: "/r"),
            sessionID: id,
            worktree: URL(
                filePath: "/Users/a/Library/Application Support/PM/w.1"
            )
        )
        #expect(
            file.path == "/r/-Users-a-Library-Application-Support-PM-w-1/"
                + id.uuidString.lowercased() + ".jsonl"
        )
    }

    @Test func entriesReadTheSessionFile() async throws {
        let root = tempRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let worktree = URL(filePath: "/tmp/wt.1")
        let id = UUID()
        let file = DefaultLogStore.sessionFile(
            root: root,
            sessionID: id,
            worktree: worktree
        )
        try FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let text = """
        {"type":"user","message":{"content":"Go"}}
        {"type":"attachment"}
        {"type":"assistant","message":{"content":[\
        {"type":"text","text":"On it"}]}}
        """
        try text.write(to: file, atomically: true, encoding: .utf8)
        let store = DefaultLogStore(root: root)
        let entries = await store.entries(sessionID: id, worktree: worktree)
        #expect(entries.map(\.text) == ["Go", "On it"])
        #expect(entries.map(\.id) == [0, 200])
    }

    @Test func lastAssistantTextReadsTheFullText() async throws {
        let root = tempRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let worktree = URL(filePath: "/tmp/wt.2")
        let id = UUID()
        let file = DefaultLogStore.sessionFile(
            root: root,
            sessionID: id,
            worktree: worktree
        )
        try FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let long = String(repeating: "b", count: 1_000)
        let text = """
        {"type":"user","message":{"content":"Go"}}
        {"type":"assistant","message":{"content":[\
        {"type":"text","text":"\(long)"}]}}
        """
        try text.write(to: file, atomically: true, encoding: .utf8)
        let store = DefaultLogStore(root: root)
        #expect(
            await store.lastAssistantText(sessionID: id, worktree: worktree)
                == long
        )
    }

    @Test func lastAssistantTextIsNilForAMissingFile() async {
        let store = DefaultLogStore(root: tempRoot())
        #expect(
            await store.lastAssistantText(
                sessionID: UUID(),
                worktree: URL(filePath: "/tmp/none")
            ) == nil
        )
    }

    @Test func missingFileGivesNoEntriesAndFollowYieldsOnce() async {
        let store = DefaultLogStore(
            root: tempRoot(),
            pollInterval: .milliseconds(10)
        )
        let id = UUID()
        let worktree = URL(filePath: "/tmp/none")
        #expect(await store.entries(sessionID: id, worktree: worktree) == [])
        var first: [LogEntry]?
        for await entries in await store.follow(
            sessionID: id,
            worktree: worktree
        ) {
            first = entries
            break
        }
        #expect(first == [])
    }
}
