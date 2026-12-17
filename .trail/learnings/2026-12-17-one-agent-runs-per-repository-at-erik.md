---
title: "One agent runs per repository at a time, held back in the pipeline rules rather than at launch"
author: Erik
date: 2026-12-17
branch: pm/issue-3
cost: { minutes: 10, tokens: 188744 }
id: l-4ce6f23f
scope: repo
status: active
src: agent
touches:
  - Sources/Core/Models/AppSettings.swift
  - Sources/Core/Services/Pipeline/DefaultPipelineEngine.swift
  - Sources/Core/Services/Pipeline/PipelineDriver.swift
  - Sources/Core/Services/Pipeline/PipelineSnapshot.swift
  - Sources/Features/Settings/ViewModels/AppSettingsViewModel.swift
  - Sources/Features/Settings/ViewModels/RepositorySettingsViewModel.swift
  - Tests/Core/Services/Pipeline/PipelineEngineCooldownTests.swift
  - Tests/Core/Services/Pipeline/PipelineFixtures.swift
---

## Decided
The owner asked (issue 3 comments) for fast polling, one Claude instance per repository, and a cooldown after a successful step. The gate lives in the pipeline engine, so a held-back start also holds back its status change and "comment processed" mark. Follow-ups of a finished run skip the cooldown.

## Tried and ruled out
Gating only in the driver when it launches: the engine has already queued "mark processed", so the user's comment or review feedback would be lost.

## Watch out
The agent build wrapper refuses this project: its build-script check matches the stock ENABLE_USER_SCRIPT_SANDBOXING setting. Do not work around the guard; it needs a fix.

In the code: DefaultPipelineEngine canStart, AppSettings.cooldownSeconds, PipelineDriver deciding.
