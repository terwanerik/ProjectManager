import Foundation

nonisolated public enum SettingsDiff {
    /// Line diff of the two pretty JSON encodings. Empty when encoding fails.
    public static func lines(
        from old: AppSettings,
        to new: AppSettings
    ) -> [DiffLine] {
        do {
            return lines(
                from: String(
                    decoding: try SettingsJSON.encode(old),
                    as: UTF8.self
                ),
                to: String(
                    decoding: try SettingsJSON.encode(new),
                    as: UTF8.self
                )
            )
        } catch {
            return []
        }
    }

    /// Longest common subsequence over lines.
    public static func lines(from old: String, to new: String) -> [DiffLine] {
        let a = old.split(separator: "\n", omittingEmptySubsequences: false)
        let b = new.split(separator: "\n", omittingEmptySubsequences: false)
        var table = Array(
            repeating: Array(repeating: 0, count: b.count + 1),
            count: a.count + 1
        )
        for i in stride(from: a.count - 1, through: 0, by: -1) {
            for j in stride(from: b.count - 1, through: 0, by: -1) {
                table[i][j] = a[i] == b[j]
                    ? table[i + 1][j + 1] + 1
                    : max(table[i + 1][j], table[i][j + 1])
            }
        }
        var result: [DiffLine] = []
        func append(_ kind: DiffLineKind, _ text: Substring) {
            result.append(
                DiffLine(id: result.count, kind: kind, text: String(text))
            )
        }
        var i = 0
        var j = 0
        while i < a.count && j < b.count {
            if a[i] == b[j] {
                append(.unchanged, a[i])
                i += 1
                j += 1
            } else if table[i + 1][j] >= table[i][j + 1] {
                append(.removed, a[i])
                i += 1
            } else {
                append(.added, b[j])
                j += 1
            }
        }
        while i < a.count { append(.removed, a[i]); i += 1 }
        while j < b.count { append(.added, b[j]); j += 1 }
        return result
    }
}
