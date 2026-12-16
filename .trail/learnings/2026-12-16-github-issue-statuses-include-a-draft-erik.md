---
title: "GitHub issue statuses include a Draft status, and model types need explicit public inits"
author: Erik
date: 2026-12-16
branch: build/v1
cost: { minutes: 1, tokens: 925 }
id: l-9a09816e
scope: repo
status: active
src: agent
---

## Decided
- Board columns come from GitHub native issue statuses, read by name through GraphQL `planningStatuses`. The repo also has a "Draft" status (category backlog) that the design docs say does not exist: it maps to the Backlog column and the app never sets it.
- Status ids differ per repository: resolve by name, cache per repo, never hard-code.
- Every public struct gets an explicit `public init`: the implicit memberwise init is internal and cannot be used in public default arguments.

## Watch out
- xcbeautify output alone hid a failed test build (0 tests, result unknown). Check the raw xcodebuild exit code and `** TEST FAILED **` too.

In the code: docs/handoff/SPIKES.md, Sources/Core/Models/IssueStatus.swift (init(gitHubName:)).
