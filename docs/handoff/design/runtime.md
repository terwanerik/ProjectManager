# Agents, runner and coordinator

## One space per run

- Each run gets its own git worktree under `~/Library/Application Support/Project Manager/worktrees/<repo>/<issue>`.
- Claude Code runs sandboxed: home folder hidden, writes limited to the worktree, network limited to GitHub, a path guard hook for file tools, private signing keys denied. This carries over TabBook's setup.
- After a run the worktree is removed. A stopped or failed run with unpushed work keeps it until you discard it (TabBook loses that work).
- Memory is one folder of notes per repository, outside the worktree, that you can read and delete in Settings.
- One lock per issue. Interrupted runs resume on launch. A run stops after its time limit.

## The runner

The app installs and supervises the GitHub Actions self-hosted runner as a login item, one registration per repository. Workflow jobs are **not** inside the agent sandbox: they run as your user. So:

- Changes to `.github/workflows` and build scripts wait for your approval by default.
- Do not attach the runner to a public repository that runs workflows for forks.
- Issue and comment text is untrusted. By default only collaborators can start an agent.

## Coordinator

One Claude Code session per tracked repository, hosted in Rex (`rex new pm-tabbook …`). The app shows the transcript and types with `rex send`; Rex on iPhone or iPad opens the same session. It edits the same settings file as the Settings screen, and every change shows as a diff you apply or discard.

Assumption to verify in a spike: reading the transcript file and sending input through Rex is reliable enough for a native chat view. If it is not, show the Rex terminal instead. Optionally run the other agents in Rex too, so working and waiting states show on your phone.

## Default models

| Agent | Model |
|---|---|
| Coordinator, Triage, Test | Sonnet 5.5 |
| Comment, Build | Haiku 5.5 |
| Code | Opus 5.5 |

## Coming from TabBook

| TabBook | Project Manager |
|---|---|
| zsh script every 5 minutes, one repository | App with many repositories, interval per repository |
| GitHub Project status field | Native issue status |
| `xcodebuild` wrapper and build-runner agent | GitHub Actions on this Mac |
| Logs in `~/Library/Logs` | Live logs per agent |
| `blocked` label and a comment | Same, plus a notification and an inline answer |
| Settings spread across scripts and JSON | One settings file, edited by form or coordinator |

TabBook's `CLAUDE.md` says to run builds locally and add new issues to its project board; the new app uses issue status instead. Change those lines when you move it over.
