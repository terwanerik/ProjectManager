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
            try? FileManager.default.removeItem(
                at: url.deletingLastPathComponent()
            )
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

    @Test func corruptFileThrowsReadFailed() async throws {
        let url = tempURL()
        defer {
            try? FileManager.default.removeItem(
                at: url.deletingLastPathComponent()
            )
        }
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try "nope".write(to: url, atomically: true, encoding: .utf8)
        let store = DefaultRunStore(url: url)
        await #expect(throws: RunStoreError.self) {
            _ = try await store.load()
        }
    }
}
