import Foundation

nonisolated public enum AgentRole: String, Sendable, Hashable, Codable,
    CaseIterable
{
    case coordinator
    case triage
    case comment
    case code
    case build
    case test

    public static let stages: [AgentRole] = [.triage, .code, .build, .test]

    public var name: String {
        switch self {
        case .coordinator:
            String(
                localized: "Agent.Role.Coordinator",
                defaultValue: "Coordinator"
            )
        case .triage:
            String(localized: "Agent.Role.Triage", defaultValue: "Triage")
        case .comment:
            String(localized: "Agent.Role.Comment", defaultValue: "Comment")
        case .code:
            String(localized: "Agent.Role.Code", defaultValue: "Code")
        case .build:
            String(localized: "Agent.Role.Build", defaultValue: "Build")
        case .test:
            String(localized: "Agent.Role.Test", defaultValue: "Test")
        }
    }

    public var defaultModel: ModelChoice {
        switch self {
        case .coordinator, .triage, .test: .sonnet
        case .comment, .build: .haiku
        case .code: .opus
        }
    }
}

// Lets `[AgentRole: T]` encode as a JSON object, which the coordinator edits.
nonisolated extension AgentRole: CodingKeyRepresentable {
    public var codingKey: any CodingKey { rawValue.codingKey }

    public init?<T: CodingKey>(codingKey: T) {
        self.init(rawValue: codingKey.stringValue)
    }
}
