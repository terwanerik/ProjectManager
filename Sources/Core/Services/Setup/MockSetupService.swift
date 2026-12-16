public actor MockSetupService: SetupService {
    public var checks: [SetupCheck]
    public private(set) var runCount = 0

    public init(checks: [SetupCheck] = []) {
        self.checks = checks
    }

    public func setChecks(_ checks: [SetupCheck]) {
        self.checks = checks
    }

    public func runChecks() async -> [SetupCheck] {
        runCount += 1
        return checks
    }
}
