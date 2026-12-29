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

1. **New issue** → Triage writes an analysis into the issue (original text stays on top), sets the type, adds `ready`. If it has a blocking question, it asks and adds `blocked`; once you answer it, the app removes `blocked` and Triage adds `ready` (or asks again and re-adds `blocked`).
2. **You move it to Todo.** A Todo issue without `ready` is triaged first.
3. **Code** takes a stalled In progress issue (no active run, no pull request) first, then the top Todo issue. It sets In progress and works on a branch. Every coding run starts from the current base: the app fetches, fast-forwards the branch or moves one without commits of its own to `origin/<base>`, and Code merges `origin/<base>` before it edits.
4. **Build, then Test** run as subagents of the Code agent, locally in its worktree, with the commands from the repository's settings. Code fixes what they report until both pass, then opens the pull request ready for review. Its `PM-STAGE: <role> running|passed|failed` lines drive the Build and Test stages on the board.
5. **Comment** on an issue or pull request → Triage decides: Comment answers, or Code changes. Review feedback on a pull request goes back to Code, which first brings the branch up to date with the pull request's base. The attempts start over when you comment or give review feedback. Code only acts on review feedback for the app's own `pm/issue-<number>` pull requests, and does not start from a comment while a pull request from another branch is open for the issue (it explains that in a comment instead).
6. **Merge conflicts**: an open `pm/issue-<number>` pull request that GitHub reports as conflicting (never while it is still unknown) gets a Code run that merges the base branch into it, verifies and pushes, after any pending review feedback.
7. **Failure** that Code cannot fix within the set number of attempts → the app posts a stamped comment on the issue and adds `blocked` (it never posts twice for an already blocked issue). A comment or feedback whose run fails is tried again up to the attempt limit, after which the app does the same. Reply on GitHub or in the inspector to continue.

**Needs you** means `blocked` and the latest comment is from an agent (or there is none). It hides the moment you reply. A human reply (issue comment or PR review) removes `blocked` on the tick that starts Triage or Code; the label stays if that run cannot start yet or the attempt limit is hit.
8. **You merge.** The issue closes and lands in Done.

## Stacks (one-shotting several issues)

A **stack** is a named group of Todo issues, created on the board and kept in the repository settings (`stacks`, ordered base to tip). Every issue in it carries the GitHub label `stack:<name>`, a mirror for visibility only: a label added or removed by hand on GitHub is not read back. An issue belongs to at most one stack. Each issue keeps its own `pm/issue-<number>` branch, Code run and pull request.

- **Start condition.** A stacked issue starts only once its parent (the issue before it in the stack) has an open or merged pull request. It waits while the parent has no pull request yet, or is busy. A parent whose pull request was closed without merging blocks the child: the app comments and adds `blocked` (`stackParentClosed`). A parent that no longer exists without a pull request does not hold the child back. The Todo queue keeps the members of a stack together, in stack order, where its first member sits.
- **Base branch.** While the parent's pull request is open, the child's branch is cut from `origin/pm/issue-<parent>` and its pull request targets that branch (`--base pm/issue-<parent>`, with `Stacked on #<pr>` and `Closes #<issue>` in the body). Once the parent merged, or for the first issue, the base is the default branch. One agent per repository still runs at a time, so a stack builds in order.
- **Parent merged → retarget before cleanup.** Before a merged pull request is cleaned up, every open pull request based on its branch is retargeted to the default branch. Cleanup (which deletes the branch and worktree) waits until no open pull request is based on that branch, so GitHub never closes a child because its base disappeared. After a squash merge the child may then conflict; the merge conflict rule handles that.
- **Parent changed after review feedback.** Children are not rebased automatically. A child picks up the parent's changes on its next coding run, which includes the one for a conflict GitHub reports; nothing starts a run only because the parent moved.
- **Reordering.** The members of a stack that has started (an issue left Todo or has a pull request) can't be reordered.

## No new runs while usage ≥ limit

While the highest Claude usage percent (session or week) is at or above the usage limit (General settings, 80% by default), no new agent run starts. Manual starts from a card menu wait too. Running agents are never stopped. Unknown usage never blocks. Runs resume when usage drops below the limit or resets.

**Override.** "Use 100% until reset" (menu bar panel or General settings) lifts the limit. It ends at the earliest known reset, or, when no reset date is known, when the usage percent drops below where it was when the override began. "Stop override" ends it at once.

## Findings

A bug or loose end that is out of scope becomes a new Backlog issue, with "Filed by Code from #142". Filed issues also start with 🤖 and end with the hidden agent marker, so the board footer reads "Filed by Code". Triage and Code search open issues first to avoid duplicates.

## Who wrote a comment

Agents post as your account. Mark each agent comment with a leading 🤖 (as the earlier script does) plus a hidden `<!-- pm:agent=code run=… -->` line, so agents never answer themselves.
