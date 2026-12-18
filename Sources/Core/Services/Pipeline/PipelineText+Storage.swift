import Foundation

nonisolated extension PipelineText {
    public static func runsUnreadable(backup: String) -> String {
        String(
            localized: "Pipeline.Storage.RunsUnreadable",
            defaultValue: """
                The run history could not be read. The old file was kept \
                as \(backup).
                """
        )
    }

    public static var runsNotMoved: String {
        String(
            localized: "Pipeline.Storage.RunsNotMoved",
            defaultValue: """
                The run history could not be read, and the file could not \
                be moved aside. New runs are not saved until it is fixed.
                """
        )
    }

    public static func processedUnreadable(backup: String) -> String {
        String(
            localized: "Pipeline.Storage.ProcessedUnreadable",
            defaultValue: """
                The list of handled comments could not be read. The old \
                file was kept as \(backup). Older pending comments may be \
                skipped.
                """
        )
    }

    public static var processedNotMoved: String {
        String(
            localized: "Pipeline.Storage.ProcessedNotMoved",
            defaultValue: """
                The list of handled comments could not be read, and the \
                file could not be moved aside. Agents wait until it is \
                fixed.
                """
        )
    }
}
