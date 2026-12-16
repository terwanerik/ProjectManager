import Foundation

/// Decides whether a change touches files that can run code on the runner.
nonisolated public enum WorkflowChangeGuard {
    private static let sensitiveNames: Set<String> = [
        "Makefile", "Package.swift", "Gemfile", "Podfile", "Fastfile",
        "package.json", "Brewfile", "Mintfile", "project.pbxproj",
        "project.xcproj"
    ]

    public static func requiresApproval(_ paths: [String]) -> Bool {
        paths.contains { path in
            let name = path.split(separator: "/").last.map(String.init) ?? path
            return path.hasPrefix(".github/")
                || path.hasPrefix("ci_scripts/")
                || path.hasPrefix("scripts/")
                || path.contains("/scripts/")
                || path.hasPrefix(".githooks/")
                || path.contains("/.githooks/")
                || path.hasSuffix(".sh")
                || path.hasSuffix(".xcconfig")
                || Self.sensitiveNames.contains(name)
        }
    }
}
