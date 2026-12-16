import Foundation

public actor DefaultTokenProvider: TokenProvider {
    private let runner: any ProcessRunner
    private let locator: any ExecutableLocator
    private let maxAge: Duration
    private var cached: (token: String, at: ContinuousClock.Instant)?

    public init(
        runner: any ProcessRunner = DefaultProcessRunner(),
        locator: any ExecutableLocator = DefaultExecutableLocator(),
        maxAge: Duration = .seconds(60)
    ) {
        self.runner = runner
        self.locator = locator
        self.maxAge = maxAge
    }

    public func token() async throws(GitHubError) -> String {
        if let cached, ContinuousClock.now - cached.at < maxAge {
            return cached.token
        }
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
            cached = (token, .now)
            return token
        } catch {
            // Never log or surface the process output: it may hold the token.
            throw .notSignedIn
        }
    }
}
