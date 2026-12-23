# Pipeline and statuses

## Board columns are issue statuses

GitHub's native issue statuses, no Project needed. They are in public preview, so keep all status reads and writes in one service.

| Column | Status | Who sets it |
|---|---|---|
| Backlog | Backlog, or no status (older issues) | GitHub, on new and reopened issues |
| Todo | Todo | You |
| In progress | In progress | App, or GitHub when a draft pull request is linked |
| In review | In review | GitHub, when the pull request is ready for review |
| Done | Done | GitHub, when the issue closes as completed |

`Not planned` and `Duplicate` close an issue and are hidden behind a filter. A status can be changed but not removed. There is no Draft status; draft belongs to pull requests.

API: REST `status` on the issue, or GraphQL `status` and `setIssueStatus`.

**Assignment starts work.** GitHub moves a Backlog issue to Todo when a person is assigned, which starts Code. Agents never assign anyone, and the app says so next to the assignee control.

Labels remain only for what status cannot say: `ready` (triaged) and `blocked` (needs you). Type: `bug`, `enhancement` or `documentation`.

## The relay

1. **New issue** → Triage writes an analysis into the issue (original text stays on top), sets the type, adds `ready`. If it has a blocking question, it asks and adds `blocked`; once you answer it, Triage removes `blocked` and adds `ready`.
2. **You move it to Todo.** A Todo issue without `ready` is triaged first.
3. **Code** takes a stalled In progress issue (no active run, no pull request) first, then the top Todo issue. It sets In progress and works on a branch.
4. **Build, then Test** run as subagents of the Code agent, locally in its worktree, with the commands from the repository's settings. Code fixes what they report until both pass, then opens the pull request ready for review. Its `PM-STAGE: <role> running|passed|failed` lines drive the Build and Test stages on the board.
5. **Comment** on an issue or pull request → Triage decides: Comment answers, or Code changes. Review feedback on a pull request goes back to Code. The attempts start over when you comment or give review feedback. Code only acts on review feedback for the app's own `pm/issue-<number>` pull requests, and does not start from a comment while a pull request from another branch is open for the issue (it explains that in a comment instead).
6. **Merge conflicts**: an open `pm/issue-<number>` pull request that GitHub reports as conflicting (never while it is still unknown) gets a Code run that merges the base branch into it, verifies and pushes, after any pending review feedback.
7. **Failure** that Code cannot fix within the set number of attempts → the app asks you instead. A comment or feedback whose run fails is tried again up to the attempt limit, after which the app asks you.
8. **You merge.** The issue closes and lands in Done.

## No new runs while usage ≥ limit

While the highest Claude usage percent (session or week) is at or above the usage limit (General settings, 80% by default), no new agent run starts. Manual starts from a card menu wait too. Running agents are never stopped. Unknown usage never blocks. Runs resume when usage drops below the limit or resets.

**Override.** "Use 100% until reset" (menu bar panel or General settings) lifts the limit. It ends at the earliest known reset, or, when no reset date is known, when the usage percent drops below where it was when the override began. "Stop override" ends it at once.

## Findings

A bug or loose end that is out of scope becomes a new Backlog issue, with "Filed by Code from #142". Triage and Code search open issues first to avoid duplicates.

## Who wrote a comment

Agents post as your account. Mark each agent comment with a leading 🤖 (as the earlier script does) plus a hidden `<!-- pm:agent=code run=… -->` line, so agents never answer themselves.
