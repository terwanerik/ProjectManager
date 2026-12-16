import Foundation

public actor MockExecutableLocator: ExecutableLocator {
    public var error: ProcessError?
    public private(set) var calls: [String] = []

    public init(error: ProcessError? = nil) {
        self.error = error
    }

    public func setError(_ error: ProcessError?) {
        self.error = error
    }

    public func locate(_ name: String) async throws(ProcessError) -> URL {
        calls.append(name)
        if let error { throw error }
        return URL(filePath: "/usr/bin/\(name)")
    }
}
