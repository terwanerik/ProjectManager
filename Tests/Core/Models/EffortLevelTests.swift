import Testing
@testable import ProjectManager

struct EffortLevelTests {
    @Test func rawValuesMatchTheCLINames() {
        #expect(
            EffortLevel.allCases.map(\.cliName)
                == ["low", "medium", "high", "xhigh", "max"]
        )
    }

    @Test func standardIsMedium() {
        #expect(EffortLevel.standard == .medium)
    }
}
