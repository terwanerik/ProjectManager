# Project Manager

A macOS app that runs Claude Code agents on your GitHub issues.

## Why

Project Manager turns your GitHub issue board into a relay of Claude Code agents, and you stay the reviewer. You file and prioritise issues. Triage analyses them. Code implements each one in its own worktree, and has Build and Test subagents verify it locally. The app then opens a pull request ready for review, and your review feedback goes back to Code. Agents never merge, close or assign. You merge.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/board-dark.png">
  <img src="docs/images/board.png" alt="The board with issues in Backlog, Todo, In progress, In review and Done">
</picture>

## Screenshots

*The screenshots show demo data.*

**Agents:** every run, live, with its log.

<img src="docs/images/agents.png" alt="The Agents view with running, queued and recent runs" width="800">

**Coordinator:** ask what is waiting on you, or change settings in plain words.

<img src="docs/images/coordinator.png" alt="The Coordinator chat" width="800">

**Issue inspector:** stage progress, the history, and the comments.

<img src="docs/images/inspector.png" alt="The issue inspector" width="320">

## How it works

1. A new issue lands in Backlog. Triage writes an analysis into the issue, sets its type and marks it `ready`. If it has a blocking question, it asks and marks it `blocked`; once you reply, the app removes `blocked` and Triage adds `ready`, or asks again and re-adds `blocked`.
2. You move the issue to Todo. A Todo issue that is not yet `ready` is triaged first.
3. Code takes the top Todo issue, sets it In progress and works on a branch in its own worktree.
4. Build, then Test, run as subagents of Code, locally, with the commands from the repository's settings. Code fixes what they report until both pass.
5. Code opens a pull request ready for review, and the issue moves to In review. Review feedback and comments go back to Code (or to a reply, when a comment only needs an answer).
6. You merge. The issue closes and lands in Done.

You stay in control:

- Drag cards to reorder Todo. Code takes the top one first.
- Use the card menu to run Triage or Code by hand.
- Stop an agent, or close an issue as won't fix, from the card menu.
- An issue marked `blocked` whose latest comment is not yours shows Needs You. It hides as soon as you reply, on GitHub or in the inspector's comment box. A human reply (issue comment or PR review) clears `blocked` and always starts Triage or Code.

## Install

1. Download `ProjectManager-<version>.dmg` from the [latest release](https://github.com/terwanerik/ProjectManager/releases/latest).
2. Open it and drag Project Manager to Applications.
3. On first launch, the Set Up window checks the requirements and shows the commands that fix what is missing.
4. Add a repository by choosing its local clone.

The app updates itself (Sparkle). Choose "Check for Updates…" in the app menu to check now.

Requirements:

- macOS 26 or later
- Homebrew (https://brew.sh), used by the install commands below
- Xcode (to build projects and to build this app)
- Command line tools: `xcode-select --install`
- GitHub CLI: `brew install gh`, then `gh auth login --scopes repo`
- Claude Code: `curl -fsSL https://claude.ai/install.sh | bash`, then `claude auth login` (a claude.ai login)
- Optional: Rex, to manage the Coordinator from the app (without it the Coordinator opens in Terminal)

## Getting started

1. Open the app. Reopen the Set Up window any time from the app menu with Check Setup.
2. Add a repository by choosing its local clone.
3. Open the repository's settings and check the build and test commands (detected from the project; if left empty, the agent uses the commands in the repository's CLAUDE.md).
4. Put an issue on the board. Triage analyses it, then Code implements it, runs Build and Test subagents until both pass, and opens a pull request ready for review. Review feedback on the pull request goes back to Code. Agent comments on GitHub are marked with 🤖.

## Safety

- Agents run with a fixed permission list: tools not on it are denied, and merge, close, assign, `gh api`, curl/wget, force-push and pushes to main/master are blocked.
- Agents never merge, close or assign.
- Agents ignore your own Claude Code hooks and plugins, and each works in its own worktree.

---

## Building from source

```sh
xcodebuild -project ProjectManager.xcodeproj -scheme ProjectManager -destination 'platform=macOS' build
```

## Releasing

1. Tag `vX.Y.Z` and push the tag.
2. Xcode Cloud builds, notarizes and staples the app. Its pre-build script sets the version from the tag and the build number from Xcode Cloud.
3. The `Release` GitHub workflow waits for that build, wraps the app in a DMG, signs it for Sparkle and creates the GitHub release with the DMG and `appcast.xml`.
4. Installed apps update through Sparkle, which reads the appcast from the latest release.

The `Release` workflow runs on Linux. To rerun a failed release, start it by hand and enter the tag. Tick `dry_run` to build everything without creating a release: the DMG and appcast are uploaded as the `release-preview` artifact.

One-time setup:

- In App Store Connect, create an API key with the Developer role. Add these repository secrets: `ASC_KEY_ID`, `ASC_ISSUER_ID` and `ASC_PRIVATE_KEY` (the contents of the `.p8` file).
- Run Sparkle's `generate_keys`. Add the private key as the secret `SPARKLE_PRIVATE_KEY`, and put the public key in `Sources/Project/Info.plist` as `SUPublicEDKey`.
- Add the repository variable `XCODE_CLOUD_PRODUCT_ID` (the product ID of the Xcode Cloud workflow).

To redraw the DMG background, run `swift scripts/release/render-dmg-background.swift` from the repository root. Then regenerate the window layout on a Mac with `scripts/release/capture-dmg-layout.sh` and commit `Release/dmg-DS_Store`.

## License

MIT, see LICENSE.
