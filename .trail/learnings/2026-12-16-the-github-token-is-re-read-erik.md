---
title: "The GitHub token is re-read every minute, and a 404 when writing workflow files means the workflow scope is missing"
author: Erik
date: 2026-12-16
branch: main
cost: { minutes: 17, tokens: 126046 }
id: l-f6c5c9c1
scope: repo
status: active
src: agent
touches:
  - ProjectManager.xcodeproj/project.xcproj
  - ProjectManager.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved
  - ProjectManager.xcodeproj/xcshareddata/xcschemes/ProjectManager.xcscheme
  - README.md
  - Sources/App/AppEnvironment.swift
  - Sources/App/BackgroundLoop.swift
  - Sources/App/FeatureViews.swift
  - Sources/App/ProjectManagerApp.swift
  - Sources/App/ShellMenuCommands.swift
  - Sources/App/WindowRootView.swift
---

## Decided
The token from `gh auth token` is cached for 60 seconds only. When the user ran `gh auth refresh --scopes workflow` while the app was running, the app kept using the old token, and "Add workflows" failed with "GitHub could not find that."

## Watch out
GitHub's contents API answers 404, not 403, when a token without the `workflow` scope writes under `.github/workflows`. The installer turns a 404 from `putFile` into `GitHubError.workflowScopeMissing`, because the earlier calls have already shown that the repository and branch exist.

In the code: DefaultTokenProvider (maxAge), DefaultWorkflowInstaller (catch .notFound).
