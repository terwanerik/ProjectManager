import AppKit
import Testing
@testable import ProjectManager

@MainActor
struct WindowTabbingTests {
    @Test func dotHasFixedSizeConstraints() {
        let dot = TabbingHostView.dot()
        #expect(!dot.translatesAutoresizingMaskIntoConstraints)
        let sizes = dot.constraints.map(\.constant)
        #expect(dot.constraints.count == 2)
        #expect(sizes.allSatisfy { $0 == Padding.xs })
    }
}
