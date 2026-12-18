/// Which environment the app launches with. A test host must never use
/// live services, or a test run resumes real agent runs.
public nonisolated enum LaunchMode {
    case live
    case demo
    case testHost

    public init(arguments: [String], environment: [String: String]) {
        if environment["XCTestConfigurationFilePath"] != nil
            || environment["XCTestBundlePath"] != nil {
            self = .testHost
        } else if arguments.contains("--demo") {
            self = .demo
        } else {
            self = .live
        }
    }
}
