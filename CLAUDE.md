# macOS Project Conventions

Swift 6, SwiftUI, macOS 26+, SwiftPM, MVVM with `@Observable`.

## Tooling
Call `xcodebuild` directly (XcodeBuildMCP is unreliable). Discover names first, never guess:
```sh
xcodebuild -list                          # schemes (add -project/-workspace if several)
```
Xcode 27.2+ projects have `<Name>.xcodeproj/project.xcproj` (JSON-like, trailing commas) instead of `project.pbxproj`. If one exists (`ls -d *.xcodeproj/project.xcproj`), load the `xcproj-reader` skill before reading or editing it.

Build / test / clean (`-workspace X.xcworkspace` instead of `-project` if one exists):
```sh
D='platform=macOS'
xcodebuild -project X.xcodeproj -scheme <Scheme> -destination "$D" build
xcodebuild -project X.xcodeproj -scheme <Scheme> -destination "$D" test
xcodebuild -project X.xcodeproj -scheme <Scheme> clean
```
- Single test: `-only-testing:<Target>/<Suite>/<test>`.
- Swift package without a project: run from the package dir with `-scheme <Package>`.
- Cut output: `-quiet` and always pipe through `xcbeautify` (always installed).

## Agent roles
The main session runs on Opus and never writes code itself.
- **Opus (main):** triages the request, reads the code, decides the design, and hands each slice to a Sonnet subagent (Agent tool, `model: "sonnet"`). The brief names the files to create or edit, the types and signatures, the behaviour, the tests to write, and the CLAUDE.md rules that apply. Sonnet gets no design choices left to make. Opus reviews the diff and sends any fixes back to Sonnet as a new brief.
- **Sonnet:** writes all code (features, fixes, tests) exactly as briefed. It does not run builds or tests. If the brief is unclear or wrong, it stops and reports instead of guessing.
- **Haiku:** runs `xcodebuild` build/test/clean (Agent tool, `model: "haiku"`) with the exact commands from Opus, always piped through `xcbeautify`. It reports pass/fail plus failing test names or `error:` lines (file:line). It never fixes, edits, investigates or retries with changes.
- Loop: Opus briefs → Sonnet writes → Haiku verifies → Opus reads the report and briefs Sonnet on fixes → Haiku verifies again.

## Structure
```
App/ or Main/        # Entry point, root views
Features/<Name>/     # Models, Navigation, Repositories, Services, ViewModels, Views
Core/                # Shared: DesignSystem, Networking, Services, Extensions
Resources/           # Assets, Localizations
Project/             # Info.plist, entitlements, build config
<App>Tests/          # Mirrors Features/ and Core/
```

## Architecture
API (DTOs) → SwiftData (models) → Repository → ViewModel → View. Each layer depends only on the one before it.
- **Services** wrap a capability (`LocationService`, `AudioService`, `VideoGeneratorService`) and may be used by any layer except Views. Shared across features: `Core/Services/`; one feature: `Features/<Name>/Services/`.
- **Views** depend only on their ViewModel, never on Services or Repositories.
- ViewModels and Services are protocols with a `Default<Name>` implementation and a `Mock<Name>`.

### Main-thread hangs
Keep disk and decode work off main. Past Instruments hangs (hundreds of ms) came from:
- **Default isolation:** with `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`, unmarked types are main-actor, so an API client or parser decodes JSON on main. Mark pure I/O and parsing types (and their protocols) `nonisolated`, and their mocks `Sendable`.
- **SwiftData writes:** never `save()` on `mainContext` from a `@MainActor` repository. Upsert and save in a plain `actor` store with its own `ModelContext(container)`, return `PersistentIdentifier`s, resolve them with `mainContext.model(for:)`.
- **Not `@ModelActor`:** its executor ran on main even inside `Task.detached`. Use a plain `actor`; test that `Thread.isMainThread == false` inside an actor method.
- **Stale main objects:** the main context ignores other contexts' saves; `fetch` doesn't refresh and `rollback()` crashes ("instance was destroyed"). Apply the response onto the resolved object (`update(from:)`), set `mainContext.autosaveEnabled = false` so that mirror isn't saved twice, and save explicitly if main-context code edits models. `@Transient` values exist only on the main object.
- **Batching:** one `fetch` (`ids.contains`) and one `save()` per batch, never per item.
- **Verify:** tests prove persistence and thread, not hang time. Confirm with a fresh Instruments Hangs recording.

## Swift
- Strict concurrency; heed every concurrency warning.
- `@Observable`, not `ObservableObject`. `async/await` for all async work.
- Apple's API Design Guidelines. `guard` for early exits.
- Prefer structs. Mark classes `final` where possible.
- Access control: types and members are `public` or `private`. Never `internal` in a type body, never `fileprivate`.
- File names match intent. A protocol and its implementations may share a small file (`MyViewModel.swift`: `MyViewModel`, `DefaultMyViewModel`, `MockMyViewModel`); split when it grows. Unrelated types never share a file (no `MyModels.swift`). Group files in subdirectories.
- Max line length 80. Overlong inits/functions: one parameter per line, `(` and `)` on their own lines.
- Assert on developer errors (contract violations).
- No force unwrap without justification. No `try?`: for an expected, ignorable failure (e.g. removing a file before writing), `do`/`catch` and log it.
- No deprecated APIs (no AppKit where SwiftUI suffices).

### ViewModels
- Own all UI state, including transient state (sheet flags, picker selections, dialog flags), as `{ get set }` bound via `@Bindable`.
- Own all UI text (for mockability) and all logic, including filtering.
- Expose factories for child ViewModels (`func makeDetailViewModel(for:) -> DetailVM`), with the child type as an `associatedtype` on the protocol, not `any Protocol` (existentials break `@Bindable`/`@State`).

### Errors
- Typed throws: `func foo() async throws(MyError) -> T`. Never `Result` with `async/await`.
- Closures don't infer typed throws. For configurable mocks use a stored property: `var loginError: MyError?`, then `if let loginError { throw loginError }`.
- ViewModels catch errors and expose UI state (`errorMessage: String?`), offering retry where possible. Views never `try`/`catch`.
- Error enums conform to `LocalizedError`.

### Logging
- `OSLog` `Logger`, never `print`. One `private let logger` per type: `Logger(subsystem: Bundle.main.bundleIdentifier ?? "App", category: "LocationService")` (category = type or feature).
- With Sentry or another crash/analytics service, log only through a wrapper (`LogService.debug()`, `AppLogger.error()`) that writes to `OSLog` and forwards. Reuse an existing one.
- Levels: `debug` dev detail, `info` notable events, `error` failures (ignored ones too), `fault` bugs.
- Dynamic strings are private by default; mark only non-sensitive values `.public`.

```swift
do {
    try FileManager.default.removeItem(at: url)
} catch {
    logger.error("Remove failed: \(error.localizedDescription)")
}
```

### Views
- Init takes one dependency, the ViewModel, plus plain data and event closures.
- The only `@State` is the ViewModel, set once in `init`. Calling `viewModel.makeXViewModel()` in `body` is safe (`@State` initial values are captured once per identity).
- No `@Environment` for dependency injection.
- `NavigationSplitView` or `NavigationStack` with a `Route: Hashable` enum and `navigationDestination(for:)`. Never `NavigationView`.
- Extra windows via `WindowGroup`/`Window` scenes opened with `openWindow(id:)`; settings in a `Settings` scene.
- Extract views over 100 lines into private structs in the same file, not computed properties.
- No hardcoded UI strings: strings/stringsdict files keyed `Feature.Component.String` (`Login.Form.ButtonTitle`).
- Padding and fonts from predefined sets (`Padding.m`, `Font.heading1`).
- Multiple previews per view, with mock ViewModels: empty, typical, long strings, dark and light. They are snapshot tested (see Shotty).

## Testing
- Swift Testing (`@Test`, `#expect`).
- Unit tests for all ViewModels; 80%+ coverage of business logic.
- UI tests for critical flows only, never during scaffolding.

### Snapshot tests (Shotty)
Every `#Preview` is snapshot tested with `Shotty`, from the Commons repo (`https://github.com/terwanerik/commons`), at a release newer than 0.2.0 (has `verifyPreviews(inModule:files:)` and `previewFiles(inModule:)`). Add only the `Shotty` product, to the test target.
- **Generated, one test per source file** with previews: `try await Shotty.verifyPreviews(inModule: "<AppModule>", files: ["PMButton"], accuracy: 1.0, pixelTolerance: 8, testName: "allPreviewsMatchReferences")`. Never keep Shotty's default `accuracy` (0.99): on a large screen, changed text stays under 1% of the pixels and passes. A script (e.g. this repo's `scripts/gen-snapshot-tests.py`) writes them into `ComponentSnapshotTests` (Core) and `ScreenSnapshotTests` (App, Features). Re-run it after adding or removing a file with previews; a coverage test (`Shotty.previewFiles(inModule:)`) fails until you do.
- Keep the fixed `testName`: references are `<testName>.<File>.<preview>.png`, shared by all per-file tests.
- **Layout:** mark window-level previews `.shottyLayout(.screen)`. Components use the default `.component` (natural size).
- **Test plans** (`TestPlans/`, in the scheme): **Default** skips snapshots, **PrePullRequest** runs everything. `skippedTests` doesn't skip Swift Testing suites, so generated suites use `.enabled(if:)` on an env var (e.g. `TB_SNAPSHOTS=1`) only PrePullRequest sets. Run all snapshots only before a PR (`-testPlan PrePullRequest`); while working, run just yours (`-testPlan PrePullRequest -only-testing:'<AppTests>/ScreenSnapshotTests/settingsView()'`).
- References are committed in `__Snapshots__/<TestFile>/macOS/` next to the test. Record them on one machine setup: display scale changes the images.
- A missing reference is recorded and fails: review it, run again. To accept an intended UI change, delete the changed images and re-run. Never delete references to pass a test without reviewing the diff.
- Preview capture uses SwiftUI internals (`PreviewDiscovery`), so test code only. If a preview turns unsupported after an OS update, fix Commons; don't skip the preview.

## Workflow
New feature: branch → Plan Mode (`Shift+Tab`) on Opus → Sonnet implements in slices with tests → Haiku verifies → PR.
