import Observation

@Observable
public final class MockUpdateService: UpdateService {
    public var canCheckForUpdates: Bool
    public var automaticallyChecks: Bool
    public private(set) var checkCount = 0

    public init(
        canCheckForUpdates: Bool = true,
        automaticallyChecks: Bool = true
    ) {
        self.canCheckForUpdates = canCheckForUpdates
        self.automaticallyChecks = automaticallyChecks
    }

    public func checkForUpdates() {
        checkCount += 1
    }
}
