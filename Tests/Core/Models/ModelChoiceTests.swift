import Foundation
import Testing
@testable import ProjectManager

struct ModelChoiceTests {
    @Test(arguments: [
        (ModelChoice.opus, "opus"),
        (.sonnet, "sonnet"),
        (.haiku, "haiku"),
        (.opus5_6, "claude-opus-5-6"),
        (.opus5_5, "claude-opus-5-5"),
        (.sonnet5_6, "claude-sonnet-5-6"),
        (.sonnet5_5, "claude-sonnet-5-5"),
        (.haiku5_5, "claude-haiku-5-5")
    ])
    func cliNameIsTheAliasOrFullID(choice: ModelChoice, expected: String) {
        #expect(choice.cliName == expected)
        #expect(choice.rawValue == expected)
    }

    @Test(arguments: [
        (ModelChoice.opus, ModelFamily.opus, true),
        (.sonnet, .sonnet, true),
        (.haiku, .haiku, true),
        (.opus5_6, .opus, false),
        (.opus5_5, .opus, false),
        (.sonnet5_6, .sonnet, false),
        (.sonnet5_5, .sonnet, false),
        (.haiku5_5, .haiku, false)
    ])
    func familyAndLatestFlag(
        choice: ModelChoice,
        family: ModelFamily,
        isLatest: Bool
    ) {
        #expect(choice.family == family)
        #expect(choice.isLatest == isLatest)
    }

    @Test func latestAndPinnedCoverEveryCaseOnce() {
        let combined = ModelChoice.latest + ModelChoice.pinned
        #expect(combined == ModelChoice.allCases)
        #expect(Set(combined).count == combined.count)
        let latestFlags = ModelChoice.latest.map { $0.isLatest }
        #expect(!latestFlags.contains(false))
        let pinnedFlags = ModelChoice.pinned.map { $0.isLatest }
        #expect(!pinnedFlags.contains(true))
    }

    @Test func storedFamilyNamesDecodeToTheLatestCases() throws {
        let decoded = try JSONDecoder().decode(
            [ModelChoice].self,
            from: Data(#"["opus","sonnet","haiku"]"#.utf8)
        )
        #expect(decoded == [.opus, .sonnet, .haiku])
    }

    @Test func displayNamesAreDistinct() {
        let names = ModelChoice.allCases.map(\.displayName)
        #expect(Set(names).count == names.count)
        #expect(ModelChoice.opus.displayName == "Opus (latest)")
        #expect(ModelChoice.opus5_6.displayName == "Opus 5.6")
    }
}
