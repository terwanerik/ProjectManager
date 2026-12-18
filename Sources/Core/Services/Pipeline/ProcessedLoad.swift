import Foundation

/// The result of reading `processed.json`.
nonisolated public enum ProcessedLoad: Sendable, Hashable {
    /// No file yet: the first launch.
    case missing
    case loaded(ProcessedCommentStore.Stored)
    /// The file could not be read and was moved to `backup`; nil when the
    /// move failed too.
    case unreadable(backup: String?)
}
