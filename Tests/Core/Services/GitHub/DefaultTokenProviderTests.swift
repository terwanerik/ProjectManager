import Foundation
import Testing
@testable import ProjectManager

struct DefaultTokenProviderTests {
    @Test func returnsTrimmedTokenAndCaches() async throws {
        let runner = MockProcessRunner(outputs: [
            "gh auth token": ProcessOutput(
                status: 0,
                stdout: "gho_secret\n",
                stderr: ""
            )
        ])
        let provider = DefaultTokenProvider(
            runner: runner,
            locator: MockExecutableLocator()
        )
        #expect(try await provider.token() == "gho_secret")
        #expect(try await provider.token() == "gho_secret")
        #expect(await runner.calls == ["gh auth token"])
    }

    @Test func expiredTokenIsReadAgain() async throws {
        let runner = MockProcessRunner(outputs: [
            "gh auth token": ProcessOutput(
                status: 0,
                stdout: "gho_secret\n",
                stderr: ""
            )
        ])
        let provider = DefaultTokenProvider(
            runner: runner,
            locator: MockExecutableLocator(),
            maxAge: .zero
        )
        _ = try await provider.token()
        _ = try await provider.token()
        #expect(await runner.calls == ["gh auth token", "gh auth token"])
    }

    @Test func emptyOutputIsNotSignedIn() async {
        let provider = DefaultTokenProvider(
            runner: MockProcessRunner(),
            locator: MockExecutableLocator()
        )
        await #expect(throws: GitHubError.notSignedIn) {
            try await provider.token()
        }
    }

    @Test func missingGhIsNotSignedIn() async {
        let provider = DefaultTokenProvider(
            runner: MockProcessRunner(),
            locator: MockExecutableLocator(error: .notFound("gh"))
        )
        await #expect(throws: GitHubError.notSignedIn) {
            try await provider.token()
        }
    }
}
