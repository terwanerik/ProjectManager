import Foundation

public struct LogLineModel: Identifiable, Hashable {
    public let id: Int
    public let time: String
    /// Padded to one width so the monospaced columns line up.
    public let label: String
    public let text: String
    public let kind: LogKind

    public init(
        id: Int,
        time: String,
        label: String,
        text: String,
        kind: LogKind
    ) {
        self.id = id
        self.time = time
        self.label = label
        self.text = text
        self.kind = kind
    }
}
