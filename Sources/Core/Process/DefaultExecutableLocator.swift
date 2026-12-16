import Foundation

/// Search order: overrides, /opt/homebrew/bin, /usr/local/bin,
/// ~/.local/bin, `knownLocations`, then `zsh -lc "command -v <name>"`
/// (GUI apps get no PATH).
public actor DefaultExecutableLocator: ExecutableLocator {
    public var overrides: [String: String]

    /// Where apps install their CLI without putting it on a login PATH.
    public static let knownLocations: [String: [String]] = [
        "rex": [
            NSHomeDirectory() + "/Library/Application Support/"
                + "com.superlogical.rex/RexServer/Versions/Current/"
                + "Rex Server.app/Contents/MacOS/rex",
            "/Applications/Rex.app/Contents/Helpers/"
                + "Rex Server.rex/Contents/MacOS/rex"
        ]
    ]

    private let runner: any ProcessRunner
    private let knownLocations: [String: [String]]
    private var cache: [String: URL] = [:]

    public init(
        overrides: [String: String] = [:],
        runner: any ProcessRunner = DefaultProcessRunner(),
        knownLocations: [String: [String]] =
            DefaultExecutableLocator.knownLocations
    ) {
        self.overrides = overrides
        self.knownLocations = knownLocations
        self.runner = runner
    }

    public func setOverride(_ path: String?, for name: String) {
        overrides[name] = path
        cache[name] = nil
    }

    public func locate(_ name: String) async throws(ProcessError) -> URL {
        if let cached = cache[name] { return cached }
        let fileManager = FileManager.default
        var candidates: [String] = []
        if let override = overrides[name], !override.isEmpty {
            candidates.append(override)
        }
        candidates += [
            "/opt/homebrew/bin/\(name)",
            "/usr/local/bin/\(name)",
            NSHomeDirectory() + "/.local/bin/\(name)"
        ]
        candidates += knownLocations[name] ?? []
        if let path = candidates.first(
            where: { fileManager.isExecutableFile(atPath: $0) }
        ) {
            let url = URL(filePath: path)
            cache[name] = url
            return url
        }
        let output = try await runner.run(
            URL(filePath: "/bin/zsh"),
            arguments: ["-lc", "command -v \(name)"],
            directory: nil,
            environment: nil,
            stdin: nil
        )
        let path = output.stdout
            .split(whereSeparator: \.isNewline)
            .last
            .map { String($0).trimmingCharacters(in: .whitespaces) } ?? ""
        guard
            output.status == 0,
            path.hasPrefix("/"),
            fileManager.isExecutableFile(atPath: path)
        else { throw .notFound(name) }
        let url = URL(filePath: path)
        cache[name] = url
        return url
    }
}
