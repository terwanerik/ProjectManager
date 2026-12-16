import Foundation

public actor DefaultTokenProvider: TokenProvider {
    private let runner: any ProcessRunner
    private let locator: any ExecutableLocator
    private var cached: String?

    public init(
        runner: any ProcessRunner = DefaultProcessRunner(),
        locator: any ExecutableLocator = DefaultExecutableLocator()
    ) {
        self.runner = runner
        self.locator = locator
    }

    public func token() async throws(GitHubError) -> String {
        if let cached { return cached }
        do {
            let gh = try await locator.locate("gh")
            let output = try await runner.run(
                gh,
                arguments: ["auth", "token"],
                directory: nil,
                environment: nil,
                stdin: nil
            )
            let token = output.stdout
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard output.status == 0, !token.isEmpty else {
                throw GitHubError.notSignedIn
            }
            cached = token
            return token
        } catch {
            // Never log or surface the process output: it may hold the token.
            throw .notSignedIn
        }
    }
}
