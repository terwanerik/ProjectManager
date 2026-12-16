import Foundation

/// Decides whether a change touches files that can run code on the runner.
nonisolated public enum WorkflowChangeGuard {
    public static func requiresApproval(_ paths: [String]) -> Bool {
        paths.contains { path in
            let name = path.split(separator: "/").last.map(String.init) ?? path
            return path.hasPrefix(".github/workflows/")
                || path.hasPrefix("scripts/")
                || path.hasSuffix(".sh")
                || path.hasSuffix(".xcconfig")
                || name == "Makefile"
                || name == "Package.swift"
        }
    }
}
