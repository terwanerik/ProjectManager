import Foundation

/// Pulls a repository's state from GitHub on demand.
@MainActor
public protocol IssueSyncService: AnyObject {
    /// A forced refresh ignores cached ETags.
    func refresh(_ repository: Repository, force: Bool) async
}

public final class MockIssueSyncService: IssueSyncService {
    /// Repository id and force flag of each refresh.
    public private(set) var refreshes: [(String, Bool)] = []
    /// Awaited after recording, to hold a refresh open.
    public var gate: (@MainActor () async -> Void)?

    public init() {}

    public func refresh(_ repository: Repository, force: Bool) async {
        refreshes.append((repository.id, force))
        await gate?()
    }
}
