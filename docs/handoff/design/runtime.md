# Agents and coordinator

## One space per run

- Each run gets its own git worktree under `~/Library/Application Support/Project Manager/worktrees/<repo>/<issue>`.
- Claude Code runs without its own sandbox, in the run's worktree. A settings file beside the worktree allows a fixed list of tools and denies merge, close, assign, `gh api`, curl/wget, force-push and pushes to main/master. `--permission-mode dontAsk` denies anything not allowed, and `--setting-sources project,local` skips your own hooks and plugins.
- After a run the worktree is removed. A stopped or failed run with unpushed work keeps it until you discard it (the earlier script loses that work).
- Every 10 minutes the app sweeps issues that are closed or gone: their `pm/issue-N` branch, worktree, settings file and DerivedData are removed once merging them into origin's default branch changes nothing (so rebase merges and work that landed through another pull request count). Anything else is kept and checked again later; remote branches and Claude's session logs are never touched.
- Memory is one folder of notes per repository, outside the worktree, that you can read and delete in Settings.
- One lock per issue. Interrupted runs resume on launch. A run stops after its time limit.

## Build and Test

Build and Test are subagents of the Code agent, run locally with the commands from the repository's settings. Issue and comment text is untrusted. By default only collaborators can start an agent.

## Coordinator

One Claude Code session per tracked repository, hosted in Rex (`rex new pm-fieldnote …`). The app shows the transcript and types with `rex send`; Rex on iPhone or iPad opens the same session. It edits the same settings file as the Settings screen, and every change shows as a diff you apply or discard.

Assumption to verify in a spike: reading the transcript file and sending input through Rex is reliable enough for a native chat view. If it is not, show the Rex terminal instead. Optionally run the other agents in Rex too, so working and waiting states show on your phone.

## Default models

| Agent | Model | Effort |
|---|---|---|
| Coordinator, Triage, Comment | Opus (latest) | Medium |
| Code | Sonnet (latest) | Medium |
| Build, Test | Haiku (latest) | Medium |

## Coming from a single-repository script

| Single-repository script | Project Manager |
|---|---|
| zsh script every 5 minutes, one repository | App with many repositories, interval per repository |
| GitHub Project status field | Native issue status |
| `xcodebuild` wrapper and build-runner agent | Build and Test subagents of the Code agent |
| Logs in `~/Library/Logs` | Live logs per agent |
| `blocked` label and a comment | Same, plus a notification and an inline answer |
| Settings spread across scripts and JSON | One settings file, edited by form or coordinator |

The script's `CLAUDE.md` says to run builds locally and add new issues to its project board; the new app uses issue status instead. Change those lines when you move it over.
