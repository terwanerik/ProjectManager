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

1. **New issue** → Triage writes an analysis into the issue (original text stays on top), sets the type, adds `ready`. If it has a blocking question, it asks and adds `blocked`.
2. **You move it to Todo.** A Todo issue without `ready` is triaged first.
3. **Code** takes a stalled In progress issue (no active run, no pull request) first, then the top Todo issue. It sets In progress, works on a branch and opens a **draft** pull request.
4. **Build, then Test** run as GitHub Actions on this Mac. The Build and Test agents write the workflow files, start runs and read results. Agents never run tests themselves.
5. **Failure** → Triage reads the log and sends a short brief to Code. After the set number of attempts it asks you instead.
6. **Comment** on an issue or pull request → Triage decides: Comment answers, Code changes, or Build/Test runs again. When Code changes something in review, the pull request goes back to draft.
7. **Checks pass** → the app marks the pull request ready and GitHub moves the issue to In review.
8. **You merge.** The issue closes and lands in Done.

Publish never starts by itself unless you turn that on.

## Findings

A bug or loose end that is out of scope becomes a new Backlog issue, with "Filed by Code from #142". Triage and Code search open issues first to avoid duplicates.

## Who wrote a comment

Agents post as your account. Mark each agent comment with a leading 🤖 (as TabBook does) plus a hidden `<!-- pm:agent=code run=… -->` line, so agents never answer themselves.
