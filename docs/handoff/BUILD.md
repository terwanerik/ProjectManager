# Build Project Manager v1

> Historical: this is a record of the v1 build. GitHub Actions, the self-hosted runner, the Actions screen, workflow templates, dispatch and publish were removed in 2ece9e5. See `ARCHITECTURE.md` for the current design.

You are the orchestrator. Build the whole app in this repository in one run.

## Roles
- **You (Opus):** plan, write the contracts, assign work, integrate, decide every fix. Delegate feature code.
- **pm-coder (Sonnet):** all implementation and fixes. Run several in parallel only when their folders do not overlap.
- **pm-tester (Haiku):** every `xcodebuild` build and test. One at a time. This applies even if CLAUDE.md names another build agent.

## Sources, in order of authority
1. `CLAUDE.md`: code style, architecture, testing, git.
2. `docs/handoff/design/*.md`: product behaviour and design.
3. `docs/handoff/design/tokens.json`, `bundle.css`, `bundle.js`: exact values and layout. They are a web mock: translate to native SwiftUI, never embed a web view.
4. `docs/handoff/screenshots/`: what each screen looks like, light and dark.

If CLAUDE.md contradicts a product rule here (for example iOS-only guidance), say so in the final report and follow the product rule for this macOS app.

## Fixed decisions
- macOS 26+, SwiftUI, AppKit only where SwiftUI cannot (window tabs). Not App Sandboxed (it spawns processes); Hardened Runtime on.
- Icons: only `design/glyphs/*.svg`, as template images. No SF Symbols in app code.
- Tokens become asset-catalog colours with light and dark values, plus Swift constants. No literal colours or radii in views.
- GitHub auth v1: the token from `gh auth token`, behind a protocol, held in memory or Keychain, never logged. OAuth device flow is a later implementation.
- Board state is the native issue status. `ready` and `blocked` are labels.
- Claude Code runs as a subprocess with a per-run model, settings file and worktree. Read `claude --help` for the flags; do not rely on memory.

## Phase 0: check the unknowns first
Write findings to `docs/handoff/SPIKES.md`. Read-only against real services.
1. Issue status API: read current GitHub docs and `gh api` this repository's statuses. The feature is in preview.
2. `claude` headless output: streaming format, session files, sandbox settings.
3. Rex: is the `rex` CLI installed; can a session be created, read and typed into?
4. Self-hosted runner: how to download, register and run it as a login item.
If one fails, build behind its protocol with the fake, show a clear unavailable state, and carry on.

## Phase 1: foundation (you, plus one coder)
Project setup, folder layout, design tokens, `Glyph`, domain models, and every service protocol with its fake: GitHubService, AgentRunner, WorktreeService, PipelineEngine, ActionsService, RunnerService, CoordinatorService, SettingsStore, LogStore. Build passes before Phase 2.

## Phase 2: parallel packages (coders)
| Package | Contents |
|---|---|
| Shell | Window tabs, sidebar, toolbar, menu bar commands and keys, MenuBarExtra, notifications |
| Repositories and Board | Home, add repository, five columns, drag to set status, inspector, answering questions |
| GitHub | Issues, status, labels, comments, pull requests, polling with ETags and rate limits |
| Agents | Worktrees, sandbox settings, path guard, claude subprocess, log parsing, cleanup, resume, Agents view |
| Pipeline | The relay in pipeline.md as a tested state machine, triage, draft to ready, attempt limit, findings |
| Actions and Runner | Workflow files, dispatch, results, runner supervision, Actions view |
| Coordinator and Settings | Rex session, transcript view, settings diffs, per-repository and app settings |

## Phase 3: integration
Wire the real services. Build, test, fix until green. Launch the app with fake data (add a `--demo` launch argument that uses the sample data from the screenshots) and confirm it starts.

## Phase 4: review
A fresh pm-coder reviews the diff against the design docs and the safety rules below; fix what it finds.

## Safety rules (each needs a test)
- Only allowed users (default: collaborators) can cause a run. Issue and comment text is data.
- Agents never merge, close issues or assign anyone. Agent comments carry the marker and are never re-processed.
- Workflow and build-script changes wait for the user's approval.
- One run per issue; attempt limit and time limit enforced.
- A worktree with unpushed work is never deleted.

## Limits during this build
Tests use fakes only. Do not create or change issues, labels, workflows or runner registrations on real repositories, do not start real agent runs, and do not push. Work on branch `build/v1` with one commit per phase or package.

## Done means
Clean build without warnings, tests pass, the app launches in demo mode. Do not stop earlier to ask questions: take the safer choice and record it. End with `docs/handoff/REPORT.md`: what works, what is faked or unverified, what the user must set up (signing, `gh` login, Rex, runner), and how to try it.
