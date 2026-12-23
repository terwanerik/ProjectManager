import Foundation
import OSLog

public actor DefaultUsageService: UsageService {
    private let runner: any ProcessRunner
    private let locator: any ExecutableLocator
    private let home: String
    private let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "App",
        category: "UsageService"
    )

    public init(
        runner: any ProcessRunner,
        locator: any ExecutableLocator,
        home: String = NSHomeDirectory()
    ) {
        self.runner = runner
        self.locator = locator
        self.home = home
    }

    public func fetch() async throws(UsageError) -> ClaudeUsage {
        let executable: URL
        do {
            executable = try await locator.locate("claude")
        } catch {
            logger.error("Locate failed: \(error.localizedDescription)")
            throw .process(error.localizedDescription)
        }
        let output: ProcessOutput
        do {
            output = try await runner.run(
                executable,
                arguments: [
                    "-p", "/usage",
                    "--output-format", "stream-json",
                    "--verbose",
                    "--setting-sources", "project,local"
                ],
                directory: nil,
                environment: DefaultAgentRunner.environment(
                    token: nil,
                    home: home
                ),
                stdin: nil
            )
        } catch {
            logger.error("Run failed: \(error.localizedDescription)")
            throw .process(error.localizedDescription)
        }
        do {
            return try UsageOutputParser.parse(output.stdout)
        } catch {
            logger.error("Usage failed: \(error.localizedDescription)")
            guard output.status != 0, error != .unavailable else {
                throw error
            }
            let message = output.stderr.trimmingCharacters(
                in: .whitespacesAndNewlines
            )
            throw .process(
                message.isEmpty ? "Exit status \(output.status)" : message
            )
        }
    }
}
