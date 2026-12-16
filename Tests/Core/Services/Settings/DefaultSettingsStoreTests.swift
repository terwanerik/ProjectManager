import Foundation
import Testing
@testable import ProjectManager

struct DefaultSettingsStoreTests {
    private func makePaths() -> AppPaths {
        AppPaths(
            root: URL.temporaryDirectory
                .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        )
    }

    private func proposed() -> AppSettings {
        var settings = AppSettings(claudePath: "/bin/claude")
        settings.repositories = [
            RepositorySettings(repositoryID: "o/r", attemptLimit: 5)
        ]
        return settings
    }

    @Test func missingFileGivesDefaults() async throws {
        let store = DefaultSettingsStore(paths: makePaths())
        #expect(try await store.load() == .defaults)
    }

    @Test func roundTrip() async throws {
        let store = DefaultSettingsStore(paths: makePaths())
        try await store.save(proposed())
        #expect(try await store.load() == proposed())
    }

    @Test func writesSortedPrettyJSON() async throws {
        let paths = makePaths()
        try await DefaultSettingsStore(paths: paths).save(proposed())
        let text = try String(contentsOf: paths.settings, encoding: .utf8)
        #expect(text.contains("\n  \"claudePath\""))
    }

    @Test func applyWritesSettingsAndDeletesProposal() async throws {
        let paths = makePaths()
        let store = DefaultSettingsStore(paths: paths)
        try FileManager.default.createDirectory(
            at: paths.root,
            withIntermediateDirectories: true
        )
        try SettingsJSON.encode(proposed()).write(to: paths.proposedSettings)
        #expect(await store.proposal() == proposed())
        try await store.applyProposal()
        #expect(try await store.load() == proposed())
        #expect(await store.proposal() == nil)
    }

    @Test func discardDeletesProposal() async throws {
        let paths = makePaths()
        let store = DefaultSettingsStore(paths: paths)
        try FileManager.default.createDirectory(
            at: paths.root,
            withIntermediateDirectories: true
        )
        try SettingsJSON.encode(proposed()).write(to: paths.proposedSettings)
        try await store.discardProposal()
        #expect(await store.proposal() == nil)
        #expect(try await store.load() == .defaults)
    }

    @Test func applyWithoutProposalThrows() async {
        let store = DefaultSettingsStore(paths: makePaths())
        await #expect(throws: SettingsError.noProposal) {
            try await store.applyProposal()
        }
    }

    @Test func invalidProposalIsNotApplied() async throws {
        let paths = makePaths()
        let store = DefaultSettingsStore(paths: paths)
        try FileManager.default.createDirectory(
            at: paths.root,
            withIntermediateDirectories: true
        )
        try Data("{ nope".utf8).write(to: paths.proposedSettings)
        await #expect(throws: SettingsError.self) {
            try await store.applyProposal()
        }
        #expect(!FileManager.default.fileExists(atPath: paths.settings.path))
    }
}
