import Foundation

/// Reads the `**Blocking:**` line of an issue's `## Analysis` section.
nonisolated public enum AnalysisBlocking {
    /// True when the body has an `## Analysis` section whose last
    /// `**Blocking:**` line says `none`.
    public static func isUnblocked(body: String) -> Bool {
        var inAnalysis = false
        var last: String?
        for raw in body.split(
            separator: "\n",
            omittingEmptySubsequences: false
        ) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("#") {
                let title = line.drop { $0 == "#" }
                    .trimmingCharacters(in: .whitespaces)
                if line.hasPrefix("## ") {
                    inAnalysis = title.lowercased() == "analysis"
                }
                continue
            }
            guard inAnalysis,
                let range = line.range(
                    of: "**Blocking:**",
                    options: [.caseInsensitive, .anchored]
                )
            else { continue }
            last = String(line[range.upperBound...])
        }
        guard let last else { return false }
        let value = last.trimmingCharacters(in: .whitespaces)
            .trimmingCharacters(in: CharacterSet(charactersIn: "."))
            .lowercased()
        return value == "none"
    }
}
