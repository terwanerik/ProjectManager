import Testing
@testable import ProjectManager

struct SettingsDiffTests {
    @Test func marksAddedAndRemovedLines() {
        let lines = SettingsDiff.lines(from: "a\nb\nc", to: "a\nx\nc")
        #expect(
            lines.map(\.kind) == [.unchanged, .removed, .added, .unchanged]
        )
        #expect(lines.map(\.text) == ["a", "b", "x", "c"])
        #expect(lines.map(\.id) == [0, 1, 2, 3])
    }

    @Test func identicalTextHasNoChanges() {
        let lines = SettingsDiff.lines(from: "a\nb", to: "a\nb")
        #expect(lines.allSatisfy { $0.kind == .unchanged })
    }

    @Test func settingsDiffShowsChangedValue() {
        var changed = AppSettings.defaults
        changed.claudePath = "/bin/claude"
        let lines = SettingsDiff.lines(from: .defaults, to: changed)
        #expect(lines.contains {
            $0.kind == .added && $0.text.contains("/bin/claude")
        })
        #expect(lines.contains {
            $0.kind == .removed && $0.text.contains("claudePath")
        })
    }
}
