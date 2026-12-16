import Foundation

nonisolated public struct AgentMarker: Sendable, Hashable, Codable {
    public let role: AgentRole
    public let runID: UUID

    public init(
        role: AgentRole,
        runID: UUID
    ) {
        self.role = role
        self.runID = runID
    }

    private static let opening = "<!-- pm:agent="
    private static let closing = " -->"

    /// Finds `<!-- pm:agent=<role> run=<uuid> -->` anywhere in `body`.
    public static func parse(_ body: String) -> AgentMarker? {
        guard
            let start = body.range(of: opening),
            let end = body.range(
                of: closing,
                range: start.upperBound..<body.endIndex
            )
        else { return nil }
        let parts = body[start.upperBound..<end.lowerBound]
            .split(separator: " ")
        guard
            parts.count == 2,
            let role = AgentRole(rawValue: String(parts[0])),
            parts[1].hasPrefix("run="),
            let runID = UUID(uuidString: String(parts[1].dropFirst(4)))
        else { return nil }
        return AgentMarker(role: role, runID: runID)
    }

    public func stamp(_ body: String) -> String {
        "🤖 " + body + "\n\n" + Self.opening + role.rawValue
            + " run=" + runID.uuidString + Self.closing
    }
}
