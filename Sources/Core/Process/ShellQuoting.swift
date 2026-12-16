import Foundation

nonisolated public enum ShellQuoting {
    /// Single-quotes `value` for a POSIX shell.
    public static func quoted(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}
