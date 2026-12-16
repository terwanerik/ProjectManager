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

    public func detectCommands(
        in folder: URL
    ) async throws(LocalRepositoryError) -> VerifyCommands {
        let names: [String]
        do {
            names = try FileManager.default.contentsOfDirectory(
                atPath: folder.path
            )
        } catch {
            throw .gitFailed(error.localizedDescription)
        }
        guard let flag = Self.buildFlag(in: names) else {
            return try Self.packageCommands(in: names)
        }
        let output: ProcessOutput
        do {
            let executable = try await locator.locate("xcodebuild")
            output = try await runner.run(
                executable,
                arguments: ["-list", "-json", flag.option, flag.name],
                directory: folder,
                environment: nil,
                stdin: nil
            )
        } catch {
            throw .gitFailed(error.localizedDescription)
        }
        guard output.status == 0 else {
            throw .gitFailed(output.stderr)
        }
        return Self.commands(
            flag: flag,
            schemes: Self.schemes(fromList: output.stdout)
        )
    }

    /// A workspace wins over a project; only top-level entries count.
    nonisolated public static func buildFlag(
        in names: [String]
    ) -> (option: String, name: String)? {
        let sorted = names.sorted()
        if let name = sorted.first(where: { $0.hasSuffix(".xcworkspace") }) {
            return ("-workspace", name)
        }
        if let name = sorted.first(where: { $0.hasSuffix(".xcodeproj") }) {
            return ("-project", name)
        }
        return nil
    }

    nonisolated public static func packageCommands(
        in names: [String]
    ) throws(LocalRepositoryError) -> VerifyCommands {
        guard names.contains("Package.swift") else { throw .noBuildSystem }
        return VerifyCommands(build: "swift build", test: "swift test")
    }

    /// Schemes from `xcodebuild -list -json`.
    nonisolated public static func schemes(fromList json: String) -> [String] {
        struct Container: Decodable { let schemes: [String]? }
        struct Listing: Decodable {
            let workspace: Container?
            let project: Container?
        }
        do {
            let listing = try JSONDecoder().decode(
                Listing.self,
                from: Data(json.utf8)
            )
            return listing.workspace?.schemes ?? listing.project?.schemes ?? []
        } catch {
            return []
        }
    }

    /// The scheme named like the container, else the first one.
    nonisolated public static func commands(
        flag: (option: String, name: String),
        schemes: [String]
    ) -> VerifyCommands {
        let base = (flag.name as NSString).deletingPathExtension
        let scheme = schemes.first { $0 == base } ?? schemes.first ?? base
        let prefix = "xcodebuild \(flag.option) '\(flag.name)' "
            + "-scheme '\(scheme)' -destination 'platform=macOS' -quiet "
        return VerifyCommands(build: prefix + "build", test: prefix + "test")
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
