import Foundation

/// GitHub's strings to our models. Pure, so it is easy to test.
nonisolated public enum ActionsMapping {
    public static func fileName(of path: String) -> String {
        path.split(separator: "/").last.map(String.init) ?? path
    }

    /// `pm-build.yml` becomes "Build", `ci.yml` stays "ci".
    public static func displayName(of fileName: String) -> String {
        var name = fileName
        if name.hasSuffix(".yml") { name.removeLast(4) }
        guard name.hasPrefix("pm-") else { return name }
        return name.dropFirst(3).capitalized
    }

    public static func role(ofFile fileName: String) -> AgentRole? {
        switch fileName {
        case "pm-build.yml": .build
        case "pm-test.yml": .test
        default: nil
        }
    }

    public static func isPublish(_ fileName: String) -> Bool {
        fileName == "pm-publish.yml"
    }

    public static func status(_ value: String?) -> WorkflowRunStatus {
        switch value {
        case "completed": .completed
        case "in_progress": .inProgress
        default: .queued
        }
    }

    public static func conclusion(_ value: String) -> WorkflowConclusion? {
        switch value {
        case "success": .success
        case "failure", "timed_out", "startup_failure": .failure
        case "cancelled": .cancelled
        case "skipped", "neutral": .skipped
        default: nil
        }
    }
}
