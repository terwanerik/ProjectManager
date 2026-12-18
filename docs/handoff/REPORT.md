# Project Manager: build report

> Historical: this is a record of the v1 build. GitHub Actions, the self-hosted runner, the Actions screen, workflow templates, dispatch and publish were removed in 2ece9e5. See `ARCHITECTURE.md` for the current design.

Branch `build/v1`, one commit per phase or package, nothing pushed. Read this
with `BUILD.md`, `SPIKES.md` and `ARCHITECTURE.md` in this folder.

## Status against "Done means"

| Check | Result |
|---|---|
| Clean build without warnings | Pass. A clean Debug build gives no compiler warnings. The only `warning:` line in the log is Xcode's App Intents metadata tool saying "no AppIntents.framework dependency". |
| Tests pass | Pass. 277 tests in 46 suites, default plan. |
| Launches in demo mode | Pass. Launched with `--demo` and still running after 6 s, with the Repositories window and demo data on screen. |
| Snapshot tests (PrePullRequest plan) | Pass. 19 per-file snapshot tests, 73 references, recorded on this Mac (see the snapshot note). |

## How to try it

```sh
cd ProjectManager
xcodebuild -project ProjectManager.xcodeproj -scheme ProjectManager \
  -destination 'platform=macOS' build
open "$(xcodebuild -project ProjectManager.xcodeproj -scheme ProjectManager \
  -showBuildSettings | awk '/ BUILT_PRODUCTS_DIR/{print $3}')/Project Manager.app" \
  --args --demo
```

Or in Xcode, edit the scheme and add `--demo` under Run › Arguments.

`--demo` uses in-memory demo data and mock services. It does not use GitHub,
`claude`, Rex or a runner, so it starts no agents and makes no network calls.
It shows two repositories (Fieldnote with 8 issues and 3 running agents, and
fieldnote-sync), a board with questions, agent logs, Actions and the Coordinator.

Without `--demo`, the app uses the live services and your real
`~/Library/Application Support/Project Manager/` folder.

Tests:
- The default plan runs the unit tests only.
- `-testPlan PrePullRequest` also runs the Shotty snapshots
  (`PM_SNAPSHOTS=1`). See the snapshot note below.

## What works (built and tested with fakes)

- **GitHub:**
  - Issues and comments are read over REST with an ETag probe sorted by
    `updated`. Native issue statuses are read and set through GraphQL
    `planningStatuses` / `setIssueStatus`. "Draft" maps to Backlog.
  - Labels, comments, PRs (with changed files and check rollup) and
    collaborators (push access only) are also read.
  - The token comes from `gh auth token` behind `TokenProvider`, held in
    memory and never logged.
  - The service has no merge, close or assign calls at all.
- **Pipeline (relay):**
  - The engine is pure and drives Triage → Code → Build → Test → review,
    with Comment and Coordinator roles alongside.
  - The driver runs it on each background-loop tick, after sync.
  - Triage ends its comment answers with a `PM-DECISION:` line, which the
    driver applies.
- **Agents:**
  - `claude -p` headless runs use stream-json. Each run gets a git
    worktree per issue, a per-run sandbox settings file with deny rules,
    and a path-guard hook.
  - Logs come from the stream and from the session JSONL, with resume
    after an app restart.
- **Actions and runner:**
  - Build and Test workflow templates (`workflow_dispatch` only).
  - Dispatch, run status, and a self-hosted runner that the app downloads,
    configures and supervises with restart backoff.
- **Coordinator:** a Rex session running `claude`, with the transcript read
  from the session file.
- **UI:**
  - Screens: Repositories home, Board with inspector and "Needs you",
    Agents with log, Actions, Coordinator, app and repository Settings.
  - Window tabs, sidebar, menu commands, a menu bar extra, notifications, a
    Dock badge and a login item.
  - All glyphs are template images from `design/glyphs`. All colours, radii,
    paddings and fonts come from tokens. There are no SF Symbols.

## Safety rules: where each is enforced and tested

| Rule | Enforced in | Tests |
|---|---|---|
| Only allowed users (collaborators with push access) can cause a run; issue and comment text is data | `DefaultPipelineEngine` author checks; the driver fails closed when collaborators are unknown; `PromptBuilder` fences GitHub text and strips markers until none remain | `PipelineEngineIssueTests`, `PipelineEngineCommentTests`, `PipelineDriverTests.nobodyStartsWhenCollaboratorsAreUnknown`, `PromptBuilderTests` (including nested-marker cases), `DefaultGitHubServiceTests.probeSortsByUpdatedAndCollaboratorsNeedPush` |
| Agents never merge, close or assign; agent comments carry the marker and are never re-processed | No such API on `GitHubService`; deny rules in `SandboxSettings`; prompt rule; `Comment.isFromAgent` (the marker, or the 🤖 prefix) | `SandboxSettingsTests`, `PromptBuilderTests`, `PipelineEngineCommentTests` (agent comment, unmarked 🤖 comment), `AgentMarkerTests` |
| Workflow and build-script changes wait for approval | `WorkflowChangeGuard` (`.github/`, `ci_scripts/`, any `scripts/` or `.githooks/` folder, `*.sh`, `Makefile`, `Package.swift`, project files and others; fails closed past 100 changed files); `WorkflowApproval` used by the engine **and** by the driver's Triage build/test decisions; approval keyed `PR@headSHA` | `WorkflowChangeGuardTests`, `PipelineEnginePullRequestTests`, `PipelineDriverGateTests.buildDecisionNeedingApprovalAsksAndDoesNotDispatch`, `approvedWorkflowChangeIsDispatched`, `DefaultGitHubServiceTests.decodesPullRequests` |
| One run per issue; attempt and time limits | Engine `busy` check and attempt limit; the driver's `startRun` gate (pause, active run, in-flight set, Code attempt limit); a per-issue key in `DefaultAgentRunner`; a watchdog plus `stopTimedOutRuns` | `PipelineEngineIssueTests`, `PipelineEngineSafetyTests`, `PipelineDriverGateTests` (paused, attempt limit, two starts give one run, failed, timed-out and stopped Code runs), `DefaultAgentRunnerTests` |
| A worktree with unpushed work is never deleted | `DefaultWorktreeService.remove(discardingWork: false)` throws `.unpushedWork`; the driver checks first; discarding needs a confirmation in Agents | `DefaultWorktreeServiceTests`, `PipelineDriverTests.worktreeWithUnpushedWorkIsKept`, `AgentsViewModelTests` |

## Phase 4 review: what it found and what was fixed

A fresh Sonnet reviewer read the code against the design docs and the
safety rules. The following were fixed and tested:

1. **Blocker.** Triage "build"/"test" decisions dispatched workflows without
   the approval gate. Now gated in the driver too.
2. **Blocker.** Nested markers could rebuild the data-fence end marker and
   escape the prompt quote. The markers are now stripped until none remain.
3. The issue ETag probe now sorts by `updated`. Before, changes to older
   issues went unseen.
4. A failed comment fetch no longer commits the issue list or ETag, so the
   next poll retries.
5. Old comments are seeded as processed per repository, and only once that
   repository's first sync has finished. Before, adding a repository could
   start a Triage run for every old comment.
6. The workflow guard is wider and fails closed when a PR lists more than
   100 files.
7. More sandbox deny rules:
   - `gh api`, `gh pr close`, `gh issue reopen`
   - `gh … --assignee`
   - `curl` and `wget`
   - pushes to main or master, `--all`, `--mirror`, `--delete` and
     `HEAD:` refspecs
8. The path-guard hook fails closed when `jq` is missing, the input is
   unreadable, or a path is empty.
9. When a Code run fails or times out, the issue goes back to Todo (the
   attempt limit gates the retry). A Code run stopped by the user gets the
   `blocked` label; a time-limit stop goes back to Todo.
10. Follow-up starts go through one gate (pause, one run per issue,
    attempt limit).
11. Collaborators need push access to count as allowed.
12. Comments starting with 🤖 count as agent comments even without the
    marker.
13. Placeholder repositories (not yet loaded from GitHub) are not ticked.
14. `worktrees()` lists directories only, and a stray backup file was
    removed.
15. In narrow columns, IssueCard chips now yield (`ViewThatFits`) instead
    of clipping the card.

## Faked, unverified or not built

- **Never run for real.**
  - No live agent run, workflow dispatch, label or status change, comment
    or runner registration was done. BUILD.md forbade it. Phase 0 checked
    only read-only calls (see `SPIKES.md`).
  - The GraphQL queries were checked read-only against a real repository.
    The PR query fetches 20 PRs: 50 took 5.4 s and once returned 502.
- **Runner:**
  - The download and `config.sh`/`run.sh` supervision are written and
    tested with fakes but were never run.
  - The tarball is **not checksum-verified** (to do: pin the SHA-256 for
    the runner version).
  - The registration token goes to `config.sh` as an argument, so it is
    visible in `ps` for the short time it is valid.
- **Sandbox settings:** the key names follow the earlier script's working
  `issue-agent-settings.json`. The deny rules are glob patterns and can be
  bypassed by a determined agent (for example through `git` plumbing or
  another language's HTTP client). Turn on branch protection for `main` on
  every repository: it is the real guard against merging.
- **Agents inherit your environment and can read `~/.config/gh`**, because
  `gh` needs it. That is the same as the earlier script.
- **Pagination:** comments, repositories and open issues each stop at 100,
  closed issues at 30, and PRs at the newest 20. The app does not see PRs past the newest 20, so
  it starts no pipeline work for them.
- **First sync cost:** the first refresh of a busy repository can make about
  130 comment requests.
- **Not built from the design:**
  - Publish (agent, workflow and setting).
  - Agents writing the Build/Test workflow files themselves (the
    `.writeWorkflow` prompt exists, but nothing starts it; the app installs
    its templates instead).
  - The Coordinator side panel, "Open in Rex", and the Safety/Space
    sections.
  - "Open in Rex" and "Show in Finder" on Agents.
  - The Actions screen follows the written brief (a table of workflows)
    rather than the ScreenActions screenshot.
- **Smaller known gaps:**
  - The pushed-branch check compares against `origin/main`, so worktrees
    are kept after a push (safe, but uses disk).
  - "Top of Todo" follows GitHub's `updatedAt`, not the board order.
  - A startup error is logged but not shown in the UI.
  - A changed `claude` path takes effect after a restart.
- **Snapshot references (Shotty):**
  - Recorded on this Mac in **Dark** system appearance.
  - Shotty's macOS capture (`cacheDisplay`) resolves asset-catalog colours
    with the system appearance. SwiftUI's own colours follow the window
    (light). So the "light" references show dark surfaces with dark text
    in places, and `.preferredColorScheme(.dark)` previews match the light
    ones.
  - The fix belongs in Commons: set the window's `appearance` from the
    preview's colour scheme, and draw inside
    `performAsCurrentDrawingAppearance`. It was not changed here, because
    that needs a push to Commons.
  - Re-record the references after that fix.

## CLAUDE.md conflicts (product rule followed)

- **No SwiftData.** The app is a live view of GitHub plus small JSON files.
  An in-memory `@Observable` `Workspace` is the repository layer, and
  `SettingsStore`, `RunStore` and `ProcessedCommentStore` persist JSON off
  the main actor.
- **No SF Symbols** (BUILD.md). Every icon is a design glyph.
- **AppKit** is used where SwiftUI has no API: window tabbing and the
  pasteboard.
- Strings are in `Localizable.xcstrings`, generated by
  `scripts/gen-strings.py`. It guesses `%lld` or `%@` from variable names,
  and a wrong guess crashes. The catalog was checked by hand (see
  `.trail/learnings`). Mock ViewModels keep plain English text.

## What you must set up

1. **Signing:** set your team on the ProjectManager target (Signing &
   Capabilities). App Sandbox stays off (the app spawns processes) and
   Hardened Runtime stays on.
2. **GitHub:** `gh auth login` with `repo` and `workflow` scopes. The app
   reads `gh auth token`.
3. **Claude Code:** `claude` on your PATH and logged in. Set its path in
   Settings if the app does not find it.
4. **Rex**, for the Coordinator: Rex running, with `rex` on your PATH.
5. **jq** (`brew install jq`). Without it, the agent path-guard hook denies
   every file tool.
6. **Runner, per repository:**
   - Turn it on in the repository settings. The app downloads
     actions-runner v2.339.0 (osx-arm64) and registers it, which needs
     admin rights on the repository.
   - Private repositories only. The app refuses public ones.
   - Install the Build and Test workflows from the Actions screen.
7. **Branch protection on `main`** for each repository you connect.
8. **App icon:** `Sources/Resources/AppIcon.icon` (from the design system)
   is set as `AppIcon`.
