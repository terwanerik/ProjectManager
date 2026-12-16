public actor MockLoginItemService: LoginItemService {
    public var enabled: Bool
    public var error: LoginItemError?
    public private(set) var calls: [String] = []

    public init(enabled: Bool = false) {
        self.enabled = enabled
    }

    public func setError(_ error: LoginItemError?) { self.error = error }

    public var isEnabled: Bool { enabled }

    public func setEnabled(_ enabled: Bool) async throws(LoginItemError) {
        calls.append("setEnabled \(enabled)")
        if let error { throw error }
        self.enabled = enabled
    }
}
