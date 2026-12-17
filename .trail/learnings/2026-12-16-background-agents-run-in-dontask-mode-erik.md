---
title: Background agents run in dontAsk mode because the no-prompts flag is ignored outside print mode
author: Erik
date: 2026-12-16
branch: fix/bg-agent-sessions
cost: { minutes: 1, tokens: 1427 }
id: l-ff0c3c1c
scope: repo
status: active
src: agent
---

## Decided
Agents started with `claude --bg` run with `--permission-mode dontAsk`. The settings allow Edit, Write and NotebookEdit. Sandboxed Bash stays auto-allowed (`autoAllowBashIfSandboxed`). Anything else is denied immediately, so an agent can never sit on a permission prompt.

## Tried and ruled out
`acceptEdits` with `--permission-prompts none`. The prompts flag only works together with `--print`, so a background agent whose command needed approval waited on a prompt nobody could see; `claude agents` reported it as blocked on a "permission prompt".

## Watch out
`claude agents --json --all` also lists interactive sessions, which have no `id` and a null `state`. Every field the app reads except `sessionId` must be optional, or one interactive session breaks decoding of the whole list ("session not found").

In the code: DefaultAgentRunner.arguments(for:), SessionDTO, SandboxSettings.allowRules.
