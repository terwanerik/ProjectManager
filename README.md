# Project Manager

A macOS app that runs Claude Code agents on your GitHub issues: triage, code and PR feedback, and the Code agent builds and tests every change locally before it opens a pull request. Agent comments on GitHub are marked with 🤖.

## Requirements

- macOS 26 or later
- Homebrew (https://brew.sh), used by the install commands below
- Xcode (to build projects and to build this app)
- Command line tools: `xcode-select --install`
- GitHub CLI: `brew install gh`, then `gh auth login --scopes repo`
- Claude Code: `curl -fsSL https://claude.ai/install.sh | bash`, then `claude auth login` (a claude.ai login)
- Optional: Rex, to manage the Coordinator from the app (without it the Coordinator opens in Terminal)

## Getting started

1. Open the app. The Set Up window checks everything above and shows how to fix what is missing. Reopen it any time from the app menu with Check Setup.
2. Add a repository by choosing its local folder.
3. Open the repository's settings and check the build and test commands (detected from the project; if left empty, the agent uses the commands in the repository's CLAUDE.md).
4. Put an issue on the board. Triage analyses it, then Code implements it, runs Build and Test subagents until both pass, and opens a pull request ready for review. Review feedback on the pull request goes back to Code.

## Safety

- Agents run with a fixed permission list: tools not on it are denied, and merge, close, assign, `gh api`, curl/wget, force-push and pushes to main/master are blocked.
- Agents never merge, close or assign.
- Agents ignore your own Claude Code hooks and plugins, and each works in its own worktree.

## Building from source

```sh
xcodebuild -project ProjectManager.xcodeproj -scheme ProjectManager -destination 'platform=macOS' build
```

## License

TBD
