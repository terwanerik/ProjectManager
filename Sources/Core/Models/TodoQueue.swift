import Foundation

/// The Todo queue: your order first, then first come first served.
nonisolated public enum TodoQueue {
    /// Issues listed in `order` come first, in its sequence; the rest
    /// follow oldest update first. Numbers in `order` without an issue
    /// are ignored. The members of a stack stay together, in stack
    /// order, where its first member sits.
    public static func ordered(
        _ issues: [Issue],
        by order: [Int],
        stacks: [IssueStack] = []
    ) -> [Issue] {
        let byNumber = Dictionary(
            issues.map { ($0.number, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        var seen = Set<Int>()
        let listed = order.compactMap { number -> Issue? in
            guard let issue = byNumber[number], seen.insert(number).inserted
            else { return nil }
            return issue
        }
        let rest = issues
            .filter { !seen.contains($0.number) }
            .sorted { $0.updatedAt < $1.updatedAt }
        return grouped(listed + rest, by: stacks)
    }

    private static func grouped(
        _ issues: [Issue],
        by stacks: [IssueStack]
    ) -> [Issue] {
        guard !stacks.isEmpty else { return issues }
        let byNumber = Dictionary(
            issues.map { ($0.number, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        var emitted = Set<UUID>()
        var result: [Issue] = []
        for issue in issues {
            guard let stack = IssueStack.stack(
                containing: issue.number,
                in: stacks
            ) else {
                result.append(issue)
                continue
            }
            guard emitted.insert(stack.id).inserted else { continue }
            result += stack.issues.compactMap { byNumber[$0] }
        }
        return result
    }
}
