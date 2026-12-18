import Foundation
import Testing
@testable import ProjectManager

@MainActor
struct DefaultRunStoreTests {
    private func tempURL() -> URL {
        FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
            .appending(path: "runs.json")
    }

    @Test func roundTrip() async throws {
        let url = tempURL()
        defer {
            do {
                try FileManager.default.removeItem(
                    at: url.deletingLastPathComponent()
                )
            } catch {
                Testing.Issue.record(error)
            }
        }
        let store = DefaultRunStore(url: url)
        let runs = DemoData.runs()
        try await store.save(runs)
        #expect(try await store.load() == runs)
    }

    @Test func missingFileLoadsEmpty() async throws {
        let store = DefaultRunStore(url: tempURL())
        #expect(try await store.load() == [])
    }

    @Test func corruptFileIsMovedAside() async throws {
        let url = tempURL()
        let directory = url.deletingLastPathComponent()
        defer {
            do {
                try FileManager.default.removeItem(at: directory)
            } catch {
                Testing.Issue.record(error)
            }
        }
        try FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: true
        )
        try "nope".write(to: url, atomically: true, encoding: .utf8)
        let store = DefaultRunStore(url: url)
        var backup: String?
        do {
            _ = try await store.load()
        } catch {
            if case .unreadable(let path) = error { backup = path }
        }
        let path = try #require(backup)
        #expect(path.contains("runs.unreadable-"))
        #expect(try String(contentsOfFile: path, encoding: .utf8) == "nope")
        #expect(!FileManager.default.fileExists(atPath: url.path))
    }
}
