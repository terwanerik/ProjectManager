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

    private func loaded(
        _ load: ProcessedLoad
    ) -> ProcessedCommentStore.Stored? {
        guard case .loaded(let stored) = load else { return nil }
        return stored
    }

    @Test func cleanedPullRequestsRoundTrip() async {
        defer { remove() }
        await ProcessedCommentStore(url: url).save(
            [1],
            seededRepositories: ["o/r"],
            cleaned: ["o/r#5"]
        )
        let stored = loaded(
            await ProcessedCommentStore(url: url).load()
        )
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
        let stored = loaded(
            await ProcessedCommentStore(url: url).load()
        )
        #expect(stored?.comments == [1])
        #expect(stored?.cleaned == [])
    }

    @Test func missingFileIsMissing() async {
        #expect(await ProcessedCommentStore(url: url).load() == .missing)
    }

    @Test func corruptFileIsMovedAside() async throws {
        let backup = FileManager.default.temporaryDirectory
            .appending(
                path: "\(UUID().uuidString)-dir",
                directoryHint: .isDirectory
            )
        try FileManager.default.createDirectory(
            at: backup,
            withIntermediateDirectories: true
        )
        defer {
            do {
                try FileManager.default.removeItem(at: backup)
            } catch {
                Testing.Issue.record(error)
            }
        }
        let file = backup.appending(path: "processed.json")
        try Data("nope".utf8).write(to: file)
        let load = await ProcessedCommentStore(url: file).load()
        guard case .unreadable(let moved?) = load else {
            Testing.Issue.record("Expected a backup, got \(load)")
            return
        }
        #expect(moved.contains("processed.unreadable-"))
        #expect(try String(contentsOfFile: moved, encoding: .utf8) == "nope")
        #expect(!FileManager.default.fileExists(atPath: file.path))
    }

    @Test func moveAsideInReadOnlyDirectoryReturnsNil() throws {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: true
        )
        let file = directory.appending(path: "processed.json")
        try Data("nope".utf8).write(to: file)
        try FileManager.default.setAttributes(
            [.posixPermissions: 0o555],
            ofItemAtPath: directory.path
        )
        defer {
            do {
                try FileManager.default.setAttributes(
                    [.posixPermissions: 0o755],
                    ofItemAtPath: directory.path
                )
                try FileManager.default.removeItem(at: directory)
            } catch {
                Testing.Issue.record(error)
            }
        }
        #expect(UnreadableFile.moveAside(file, now: Date()) == nil)
        #expect(FileManager.default.fileExists(atPath: file.path))
    }
}
