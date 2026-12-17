---
title: A failed triage is retried and the loop rechecks unloaded repositories within seconds
author: Erik
date: 2026-12-17
branch: main
cost: { minutes: 17, tokens: 182708 }
id: l-0315e50c
scope: repo
status: active
src: agent
touches:
  - Sources/Resources/Localizable.xcstrings
  - ".github/workflows/pm-test.yml"
  - ".github/workflows/pm-build.yml"
  - Sources/Core/Services/Agents/DefaultAgentRunner.swift
  - Sources/Core/Services/Agents/SandboxSettings.swift
  - Tests/Core/Services/Agents/DefaultAgentRunnerTests.swift
  - Tests/Core/Services/Agents/SandboxSettingsTests.swift
  - CLAUDE.md
---

## Decided
- A triage run that failed (for example the agent never started) no longer blocks the issue forever: triage starts again while every earlier triage run failed, up to the attempt limit. A stopped or succeeded triage is not retried.
- The background loop's first pass can run before the launch has swapped the placeholder repositories for GitHub's data (the Repositories view reconciles as soon as the placeholders appear). Such a pass skips the pipeline and the runner, so the loop now retries a placeholder after 5 seconds instead of the poll interval.
- When an agent run ends the driver wakes that repository's loop, so the next issue starts right away instead of after the poll interval.
- `claude --bg` picks its own session and ignores `--session-id` (it warns on stderr: "--bg manages the session id; ignoring --session-id"). The app reads the short id from the launch output line "backgrounded · <id> · <name>", finds the session by that `id` in `claude agents --json --all`, and takes the full UUID (`sessionId`) from there. The runner then sends `.started(sessionID:)` with the real UUID, and the driver stores it on the run, so logs (~/.claude/projects/<worktree>/<uuid>.jsonl) and `--resume` use it.
- The user chose: agents run without Claude's sandbox, still one git worktree per issue. Per-run settings are only permissions: allow Bash/Edit/Write/NotebookEdit/WebFetch/WebSearch (dontAsk denies anything else), and the deny rules (no merge, close, assign, push to main) stay. The build wrapper and the path-guard hook were removed with the sandbox; agents build and test as the repository's CLAUDE.md says.
- Agent sessions start with `--setting-sources project,local`, because a user-level plugin's Stop hook (trail) resumed a finished Code session, which then ended "blocked".
- A bg session state "blocked" means the agent ended its turn needing the user; in dontAsk mode nothing waits on a prompt. It counts as finished (exit 0), not as a hung prompt to stop and fail.
- The app, not the agent, moves an issue with an open pull request and no active run to In review.
- Runners live in ~/.project-manager/runner/<owner>/<name>; an old folder under Application Support is moved there on install or start.

## Watch out
- In the user's zsh, `log` is a shell function, not the system log tool: use /usr/bin/log show to read the app's OSLog output.

In the code: DefaultPipelineEngine.triageUntriagedIssues, BackgroundLoop.wake / delay(for:) / placeholderRetry, PipelineDriver.onRunFinished.
- A bg session's TMPDIR is ~/.claude/jobs/<id>/tmp, outside the agent sandbox's write list, so an agent writing temp files there is denied in dontAsk mode.

In the code: DefaultAgentRunner.shortID(inLaunchOutput:), sessionState(in:shortID:), monitor; PipelineDriver.consume.

## Tried and ruled out
- Passing our own UUID with `--session-id`: ignored with --bg, so every run failed "session not found" after the grace period while the real session kept working and the app started another.
- Runners under "~/Library/Application Support/Project Manager": the space breaks GitHub's runner ("/bin/bash: /Users/erik/Library/Application: No such file or directory") and broke the build wrapper the same way.

In the code: SandboxSettings, DefaultAgentRunner.arguments/sessionState, DefaultPipelineEngine.moveToReview, AppPaths.tools/legacyRunner, DefaultRunnerService.moveLegacyRunner.
