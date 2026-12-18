# Phase 3 integration brief

> Historical: this is a record of the v1 build. GitHub Actions, the self-hosted runner, the Actions screen, workflow templates, dispatch and publish were removed in 2ece9e5. See `ARCHITECTURE.md` for the current design.

One coder. Read `CLAUDE.md`, `docs/handoff/ARCHITECTURE.md`,
`docs/handoff/PHASE2.md` ("Common rules", "Integration seams"), then the code
in `Sources/App/`, `Sources/Features/Shell/`, and the public inits of every
`Default…` service and `Default…ViewModel`. Same common rules as Phase 2. You
may edit any file named below; nothing else without reporting first.

## 1. AppEnvironment (`Sources/App/AppEnvironment.swift`)
- `live()` builds the real services: `DefaultProcessRunner`,
  `DefaultExecutableLocator` (override `claude` with
  `settings.claudePath` when non-empty), `DefaultTokenProvider`,
  `DefaultGitHubService` (with `DefaultHTTPClient`), `DefaultActionsService`
  (with `ActionsHTTP(tokenProvider:)`), `DefaultRunnerService`,
  `DefaultWorktreeService`, `DefaultAgentRunner`, `DefaultLogStore`,
  `DefaultRunStore`, `DefaultPipelineEngine`, `DefaultSettingsStore`,
  `DefaultCoordinatorService`, `DefaultNotificationService`,
  `DefaultLoginItemService`, `AppPaths.standard`, plus `GitHubSync` and
  `PipelineDriver` (its `writeSettings` closure is not needed if the runner
  writes settings itself — check `DefaultAgentRunner`; pass a closure that
  returns the settings file URL next to the worktree without writing).
- `demo()` keeps mocks + `DemoData.workspace()`, and starts no loop.
- `func start() async` (live only): load settings into
  `workspace.settings` (`SettingsStore.load`, on error keep defaults and set
  an error line), build `workspace.repositories` from
  `settings.repositories` (placeholder `Repository` with `isPrivate: false`
  until `github.repositories()` answers, then replace with the real ones and
  set `workspace.available` to the rest), `notifications
  .requestAuthorization()`, `driver.resumeInterrupted()`, then start the
  `BackgroundLoop`.

## 2. BackgroundLoop (`Sources/App/BackgroundLoop.swift`, new)
`@MainActor public final class BackgroundLoop`: one `Task` per tracked
repository, restarted when `workspace.repositories` changes (expose
`func reconcile()` that the app calls after adding a repository). Each
iteration, in order: `sync.refresh(repo)`; Actions `runs(in:)` into
`workspace.workflowRuns` and `workflows(in:)` into `workspace.workflows`;
`runner.state(for:)` into `workspace.runnerStates`; unless paused (app-wide
`workspace.isPaused` or the repo's `isPaused`), `driver.tick(repo)`; then
notify new questions (ids not seen before → `notifications.notify`) and
`setBadge(workspace.questionCount)`; sleep the repo's `pollInterval`
(longer if `workspace.connection` is rate-limited until later). Errors
never stop the loop; log them. Tests with mocks: order of calls, paused
skips tick, new question notifies once, badge updated.

## 3. FeatureViews → real screens (`Sources/App/FeatureViews.swift`)
Replace the placeholders with the real views and `Default…ViewModel`s built
from the environment: Repositories (with `onOpen` →
`openWindow(value: WindowTarget.repository(id:))` and
`loop.reconcile()`), Board, Agents, Actions, Coordinator (start via
`.task { await viewModel.start() }` if the view doesn't already),
RepositorySettings, AppSettings (`onLaunchAtLoginChange` →
`loginItems.setEnabled`, errors to the VM's error line). The Settings scene
and MenuBarExtra use the real VMs too.

## 4. Shell ↔ Board commands
`ShellViewModel` gets a child-VM factory per CLAUDE.md: `associatedtype
Board: BoardViewModel`, `var board: Board { get }` created once per window
(the window's Board VM). Toolbar and menu commands act on it directly: New
issue → board presents its new-issue sheet; Toggle inspector → board's
inspector flag; search text → board's search; Move issue to Todo (⌘↩) →
board moves the selected issue (enabled only when an issue in Backlog is
selected). Remove the duplicated flags from `ShellViewModel`. BoardView is
built from `shell.board` in the window so they share state. Update the
Shell and Board tests for this.

## 5. Small fixes collected in review
- `RepositoryWindowView`: attention dot / counts read the live workspace.
- `PipelineDriver` gets collaborators from `GitHubSync.collaborators(for:)`
  (allowed users when `allowedUsers == .collaborators`).
- Stop in the Agents view: the VM calls `runner.stop`; let `PipelineDriver`
  own the run state change if it already does (no double writes).

## 6. Done
Previews still compile; run nothing. Report: files changed, deviations.
