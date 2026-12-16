import Foundation

public actor DefaultLocalRepositoryService: LocalRepositoryService {
    private let runner: any ProcessRunner
    private let locator: any ExecutableLocator

    public init(
        runner: any ProcessRunner = DefaultProcessRunner(),
        locator: any ExecutableLocator = DefaultExecutableLocator()
    ) {
        self.runner = runner
        self.locator = locator
    }

    public func inspect(
        _ folder: URL
    ) async throws(LocalRepositoryError) -> LocalRepository {
        let top = try await git(
            ["-C", folder.path, "rev-parse", "--show-toplevel"]
        )
        let path = top.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
        guard top.status == 0, !path.isEmpty else { throw .notARepository }
        let root = URL(filePath: path, directoryHint: .isDirectory)
        let list = try await git(["-C", path, "remote"])
        let names = list.stdout
            .split(whereSeparator: \.isNewline)
            .map { String($0).trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        let ordered = ["origin", "upstream"].filter(names.contains)
            + names.filter { $0 != "origin" && $0 != "upstream" }
        for name in ordered {
            let url = try await git(["-C", path, "remote", "get-url", name])
            guard url.status == 0 else { continue }
            if let id = Self.gitHubID(fromRemote: url.stdout) {
                return LocalRepository(root: root, gitHubID: id)
            }
        }
        throw .noGitHubRemote
    }

    /// "owner/name" for a github.com remote URL, else nil.
    nonisolated public static func gitHubID(
        fromRemote url: String
    ) -> String? {
        var text = url.trimmingCharacters(in: .whitespacesAndNewlines)
        let prefixes = [
            "git@github.com:", "ssh://git@github.com/", "git://github.com/",
            "https://github.com/", "http://github.com/"
        ]
        if let prefix = prefixes.first(where: text.hasPrefix) {
            text.removeFirst(prefix.count)
        } else if let range = text.range(of: "@github.com/"),
            text.hasPrefix("https://")
        {
            text = String(text[range.upperBound...])
        } else {
            return nil
        }
        while text.hasSuffix("/") { text.removeLast() }
        if text.hasSuffix(".git") { text.removeLast(4) }
        let parts = text.split(
            separator: "/",
            omittingEmptySubsequences: false
        )
        guard parts.count == 2, parts.allSatisfy({ !$0.isEmpty }) else {
            return nil
        }
        return text
    }

    private func git(
        _ arguments: [String]
    ) async throws(LocalRepositoryError) -> ProcessOutput {
        do {
            let executable = try await locator.locate("git")
            return try await runner.run(
                executable,
                arguments: arguments,
                directory: nil,
                environment: nil,
                stdin: nil
            )
        } catch {
            throw .gitFailed(error.localizedDescription)
        }
    }
}
