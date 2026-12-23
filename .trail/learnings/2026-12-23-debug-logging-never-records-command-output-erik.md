---
title: "Debug logging never records command output, and needs persistence turned on to be read afterwards"
author: Erik
date: 2026-12-23
branch: session-debug-logging
cost: { minutes: 12, tokens: 197068 }
id: l-88ed4732
scope: repo
status: active
src: agent
touches:
  - Sources/Core/Services/Agents/DefaultAgentRunner.swift
  - Sources/App/BackgroundLoop.swift
  - Sources/Core/Services/Pipeline/PipelineDriver.swift
  - docs/handoff/design/runtime.md
---

## Decided
- The shared process runner logs each command's argument summary, exit status, duration and output sizes, but never its stdout: the GitHub token is read with `gh auth token` through the same runner, so logging stdout would write the token to the system log.
- Prompts, comment bodies, triage briefs and agent result text are logged only as lengths. Ids, issue/PR numbers, states, paths and durations are marked public so they show in `log show`.
- The user chose to keep agent worktrees under ~/Library/Application Support/Project Manager/worktrees/<owner>/<name>/<issue>. No earlier decision ever moved them; the move to ~/.project-manager was only for the GitHub runners, whose scripts break on the space in the path. Git handles the space fine.
- Leftovers of closed or vanished issues (local pm/issue-N branch, worktree, N.settings.json, the worktree's DerivedData) are swept every 10 minutes per repository, also while it is paused. The sweep works from what is on disk minus open issues and issues with an active run, not from GitHub's closed list.
- Something is removed only when merging it into origin's default branch changes nothing: `git merge-tree --write-tree <base> <ref>` gives the same tree as `<base>^{tree}`. The user merges by rebasing, so commit-hash checks miss merged work. This content check also covers squash merges and work that landed through another pull request. Work not on the base yet is kept and checked again by later sweeps, so it goes once the other PR merges.
- Remote branches and Claude's session logs (~/.claude/projects) are never deleted: the Agents screen reads past run logs from there.
- `claude agents --json --all` can keep reporting a background session as `"state":"working"` after its turn ended; only `"status":"idle"` shows it is done (seen on TabBook #50: the run sat "running" toward the 4-hour limit). The app counts working+idle on 3 polls in a row as finished, so a session that has not begun its first turn is not cut short. `"state":"failed"` also exists and now fails the run; before, every unknown state counted as running forever.
- Once a run ends on its own (done, blocked, idle or failed) the app runs `claude stop <id>`, because finished bg sessions otherwise stay alive as idle processes. Not for runs that already stopped or hit the time limit.
- A Triage comment run without a usable `PM-DECISION:` asks the owner and blocks the issue instead of silently dropping the comment.

## Watch out
- By default macOS keeps debug and info messages only in memory, so they are gone by the time you read the log. Before reproducing a hang, turn on persistence for the app's subsystem: `sudo log config --subsystem <bundle id> --mode "level:debug,persist:debug"`. Then read with `/usr/bin/log show --debug --info --predicate 'subsystem == "<bundle id>"'`.

In the code: DefaultProcessRunner.run / summary(executable:arguments:), DefaultTokenProvider (gh auth token), DefaultAgentRunner.monitor, PipelineDriver.tick.
- The process runner used to lose output: it read pipes with readability handlers and snapshotted them when the process exited, racing the last chunk. A `git symbolic-ref` returned status 0 with 0 bytes; `stream()` dropped `echo`'s only line. Output is now complete only at EOF on both pipes, waited for at most 2 s after exit, because a child left running in the background (`sleep 6 &`) can hold the pipe open.

In the code: DefaultAgentRunner.sessionState / monitor / idlePollsBeforeDone, PipeReader, DefaultProcessRunner.run / stream, PipelineDriver.applyDecision, PipelineText.noDecision.

## Tried and ruled out
- Moving worktrees next to the clone, or into the repository: offered, and the user kept the current place.
- Driving the cleanup from GitHub's closed issues: the sync loads only the last 30 closed issues, so older leftovers would never be reached.
- Deleting branches with unmerged work when the issue closes: the user wants work kept until it is on main.

In the code: AppPaths.worktree(for:issue:), WorktreeService.sweep / DefaultWorktreeService.sweep / isOnBase, PipelineDriver.sweepIfDue (sweepInterval 600 s), docs/handoff/design/runtime.md.
