---
title: "Agents may use the canvas connector, and stage files in /tmp rather than their job folder"
author: Erik
date: 2026-12-23
branch: agent-canvas-access
cost: { minutes: 4, tokens: 93973 }
id: l-bd816da9
scope: repo
status: active
src: agent
touches:
  - ".github/workflows/release.yml"
  - scripts/release/test_xcode_cloud.py
  - scripts/release/xcode-cloud-artifact.py
  - scripts/release/xcode_cloud.py
  - README.md
  - Release/dmg-DS_Store
  - scripts/release/app_bundle.py
  - scripts/release/capture-dmg-layout.sh
  - scripts/release/make-dmg.sh
  - scripts/release/sparkle_sign.py
---

## Decided
Agent runs are in dontAsk mode, so the canvas (claude.ai artifacts) connector must be allowed explicitly. Without it, every publish_files/edit_version push was denied (17 times in past agent sessions). The server-level rule "mcp__claude-artifacts" allows all its tools. delete_artifact is denied, and a denied MCP tool is then hidden from the session entirely.
Agents also stage files outside the worktree, so ~/.claude/jobs, /tmp and /private/tmp are additionalDirectories (`~` is expanded).

## Watch out
Writes into ~/.claude/jobs are still denied, even with an explicit Edit(~/.claude/jobs/**) allow rule: Claude Code protects .claude folders. Reads there work. Agents have to write staging files to /tmp.
The canvas connector doesn't load under `claude -p`, so test its permissions with a `claude --bg` session started in a trusted folder.

In the code: Sources/Core/Services/Agents/SandboxSettings.swift (allowRules, denyRules, scratchDirectories).
