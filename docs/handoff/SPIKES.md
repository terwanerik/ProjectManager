# Phase 0 spikes

> Historical: this is a record of the v1 build. GitHub Actions, the self-hosted runner, the Actions screen, workflow templates, dispatch and publish were removed in 2ece9e5. See `ARCHITECTURE.md` for the current design.

All read-only against real services (2026-12-16).

## 1. Issue status API — works (GraphQL)
- `Issue.status` returns `PlanningStatus { id, name, category { key name state stateReason } }`.
- `Repository.planningStatuses(first:)` lists a repository's statuses. For
  `terwanerik/ProjectManager`:

  | id | name | category.key | state |
  |---|---|---|---|
  | IS_kgAA | Draft | backlog | OPEN |
  | IS_kgAC | Backlog | backlog | OPEN |
  | IS_kgAD | Todo | planned | OPEN |
  | IS_kgAE | In progress | started | OPEN |
  | IS_kgAI | In review | started | OPEN |
  | IS_kgAF | Done | completed | CLOSED/COMPLETED |
  | IS_kgAG | Not planned | not_planned | CLOSED/NOT_PLANNED |
  | IS_kgAH | Duplicate | duplicate | CLOSED/DUPLICATE |

- Write: `setIssueStatus(input: { issueId, statusId, duplicateIssueId? })`.
- **Differs from pipeline.md:** a `Draft` status exists (category backlog).
  Decision: map it to the Backlog column, never set it.
- Status ids are per repository: resolve them by **name** from
  `planningStatuses`, cache per repository, never hard-code.
- REST `GET /repos/{o}/{r}/issues` returns `ETag` and `X-RateLimit-*`
  headers, so polling with `If-None-Match` is possible for the issue list;
  status itself is read through GraphQL (point-cost rate limit).
- The repository has no issues yet; no writes were tried.

## 2. `claude` headless (v2.1.348) — works
- `claude -p <prompt> --output-format stream-json --verbose` prints one JSON
  object per line: `system/init` (has `session_id`, `cwd`, `tools`),
  `assistant` (message with content blocks), `rate_limit_event`, then a
  final `result` line with `stop_reason`, `total_cost_usd`, `usage`.
- Flags used per run: `--model <alias|id>`, `--settings <file>`,
  `--session-id <uuid>` (we pick it, so the log file is known up front),
  `--resume <id>`, `--permission-mode`, `--permission-prompts none`,
  `--max-budget-usd`, `--setting-sources`, `--add-dir`,
  `--append-system-prompt`, `--allowed-tools`/`--disallowed-tools`.
- Session file: `~/.claude/projects/<cwd with / and . as ->/<session>.jsonl`.
  Line `type`s seen: `user`, `assistant`, `attachment`, `queue-operation`,
  `api-request*`, `session-owner`, `cost-state`, `last-prompt`. The log view
  keeps `user`/`assistant` and ignores the rest.
- Sandbox: set in the per-run settings file (`sandbox` block, `permissions.deny`
  for `~/.ssh` and signing keys, a `PreToolUse` path-guard hook). The exact
  `sandbox` key names were **not** verified against docs in this spike;
  `SandboxSettings` keeps them in one type so they are easy to fix.

## 3. Rex — works
- `rex` is installed (Rex Server.app bundle, on PATH).
- `rex new pm-<repo> --json -- <command>` creates a session and prints
  `session_id`, window and block ids.
- `rex send -s <session> '<text>'` + `rex send-key -s <session> enter` types;
  `rex capture -s <session> --trim` reads screen and scrollback. Round trip
  verified with `/bin/cat`; `rex kill <session>` cleans up.
- Decision: the coordinator transcript is read from the Claude session file
  (structured), input goes through `rex send`. `rex capture` is the fallback.

## 4. Self-hosted runner — documented, not run
- Latest release v2.339.0, asset `actions-runner-osx-arm64-2.339.0.tar.gz`
  from `github.com/actions/runner/releases`.
- Register: `POST /repos/{o}/{r}/actions/runners/registration-token`, then
  `./config.sh --url https://github.com/{o}/{r} --token <t> --name <mac>
  --labels self-hosted,macOS,pm --unattended`. Run: `./run.sh`.
- Login item: the app is the supervisor (`SMAppService.mainApp`), and it
  starts/restarts `run.sh` per repository as a child process. No launchd
  plist of our own.
- Not run: the build rules forbid touching runner registrations.

## Other findings
- `gh auth status`: logged in as `terwanerik` (keyring); `gh auth token`
  is the v1 token source.
- Collaborators of this repo: `terwanerik`.
- Commons (Shotty) is reachable; latest tag `0.2.3`.
- The Claude plan's 5-hour window was at 83 % during this spike; the build
  itself may hit it.
- Session folder name (verified): every non-alphanumeric character of the
  cwd becomes `-` (`/private/tmp/pm spike_A.b` →
  `-private-tmp-pm-spike-A-b`). Worktrees under "Application Support" have a
  space, so replacing only `/` and `.` is wrong.
