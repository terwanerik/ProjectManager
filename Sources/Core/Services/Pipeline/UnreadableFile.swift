import Foundation
import OSLog

/// Keeps a file that could not be read, so the next save cannot overwrite it.
nonisolated public enum UnreadableFile {
    private static let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "App",
        category: "UnreadableFile"
    )

    /// Moves `url` to `<name>.unreadable-<yyyyMMdd-HHmmss>.json` beside it.
    /// Returns the new path, or nil when the move failed.
    public static func moveAside(_ url: URL, now: Date) -> String? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        let name = url.deletingPathExtension().lastPathComponent
        let backup = url.deletingLastPathComponent().appending(
            path: "\(name).unreadable-\(formatter.string(from: now)).json"
        )
        do {
            try FileManager.default.moveItem(at: url, to: backup)
            return backup.path
        } catch {
            logger.error("Move aside failed: \(error.localizedDescription)")
            return nil
        }
    }
}
