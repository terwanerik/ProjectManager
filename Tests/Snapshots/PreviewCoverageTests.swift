import Shotty
import Testing

/// Every source file with a `#Preview` has its own snapshot test. Cheap (it
/// only lists previews), so it runs in the default test plan, which skips
/// the snapshots themselves.
@MainActor
struct PreviewCoverageTests {
	@Test func everyPreviewFileHasASnapshotTest() {
		let discovered = Shotty.previewFiles(inModule: "ProjectManager")
		#expect(
			discovered == PreviewSnapshotFiles.all,
			"Run scripts/gen-snapshot-tests.py to update the snapshot tests."
		)
	}
}
