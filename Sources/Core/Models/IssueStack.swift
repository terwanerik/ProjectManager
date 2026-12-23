import Foundation

/// A named group of Todo issues that are built on each other.
nonisolated public struct IssueStack: Sendable, Hashable, Codable,
    Identifiable
{
    public let id: UUID
    public var name: String
    /// Issue numbers, ordered base to tip.
    public var issues: [Int]

    public static let labelPrefix = "stack:"

    /// The GitHub label that mirrors the group on its issues.
    public var label: String { Self.labelPrefix + name }

    public init(id: UUID = UUID(), name: String, issues: [Int] = []) {
        self.id = id
        self.name = name
        self.issues = issues
    }

    /// The issue this one is stacked on: the one before it in its stack.
    public static func parent(of issue: Int, in stacks: [IssueStack]) -> Int? {
        for stack in stacks {
            guard
                let index = stack.issues.firstIndex(of: issue),
                index > 0
            else { continue }
            return stack.issues[index - 1]
        }
        return nil
    }

    /// The stack an issue belongs to.
    public static func stack(
        containing issue: Int,
        in stacks: [IssueStack]
    ) -> IssueStack? {
        stacks.first { $0.issues.contains(issue) }
    }

    /// The issue stacked directly on this one.
    public static func child(of issue: Int, in stacks: [IssueStack]) -> Int? {
        for stack in stacks {
            guard
                let index = stack.issues.firstIndex(of: issue),
                index + 1 < stack.issues.count
            else { continue }
            return stack.issues[index + 1]
        }
        return nil
    }
}
