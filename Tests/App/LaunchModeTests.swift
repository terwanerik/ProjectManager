import Foundation
import Testing

@testable import ProjectManager

struct LaunchModeTests {
    @Test(arguments: [[], ["--demo"]])
    func configurationPathMeansTestHost(arguments: [String]) {
        let mode = LaunchMode(
            arguments: arguments,
            environment: ["XCTestConfigurationFilePath": "/tmp/x"]
        )
        #expect(mode == .testHost)
    }

    @Test func bundlePathMeansTestHost() {
        let mode = LaunchMode(
            arguments: [],
            environment: ["XCTestBundlePath": "/tmp/x"]
        )
        #expect(mode == .testHost)
    }

    @Test func demoArgumentMeansDemo() {
        let mode = LaunchMode(arguments: ["--demo"], environment: [:])
        #expect(mode == .demo)
    }

    @Test func noArgumentsMeansLive() {
        let mode = LaunchMode(arguments: [], environment: [:])
        #expect(mode == .live)
    }

    @Test func isTestHostProcess() {
        let mode = LaunchMode(
            arguments: ProcessInfo.processInfo.arguments,
            environment: ProcessInfo.processInfo.environment
        )
        #expect(mode != .live)

        // Without arguments, so `--demo` from the test plan cannot mask
        // broken test host detection.
        let detected = LaunchMode(
            arguments: [],
            environment: ProcessInfo.processInfo.environment
        )
        #expect(detected == .testHost)
    }
}
