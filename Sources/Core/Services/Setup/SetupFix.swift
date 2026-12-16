import Foundation

nonisolated public struct SetupFix: Sendable, Hashable {
    /// Plain sentences, in order.
    public let steps: [String]
    /// Shell commands to paste.
    public let commands: [String]
    public let learnMoreURL: URL?

    public init(
        steps: [String] = [],
        commands: [String] = [],
        learnMoreURL: URL? = nil
    ) {
        self.steps = steps
        self.commands = commands
        self.learnMoreURL = learnMoreURL
    }
}
