# Project Manager

A macOS app that runs Claude Code agents on your GitHub issues: triage, code and PR feedback, with Build and Test verification on a self-hosted runner. Agent comments on GitHub are marked with 🤖.

## Requirements

- macOS 26 or later
- Homebrew (https://brew.sh), used by the install commands below
- Xcode (to build projects and to build this app)
- Command line tools: `xcode-select --install`
- GitHub CLI: `brew install gh`, then `gh auth login --scopes repo,workflow` (the token needs the `workflow` scope to create workflow files; add it later with `gh auth refresh --scopes workflow`)
- Claude Code: `curl -fsSL https://claude.ai/install.sh | bash`, then `claude auth login` (a claude.ai login)
- jq: `brew install jq` (the agent's path guard uses it)
- Optional: Rex, to manage the Coordinator from the app (without it the Coordinator opens in Terminal)

## Getting started

1. Open the app. The Set Up window checks everything above and shows how to fix what is missing. Reopen it any time from the app menu with Check Setup.
2. Add a repository by choosing its local folder.
3. On the repository's Actions screen, check the detected build and test commands and press Add workflows. The app opens a pull request with the workflows; merging it on GitHub is your approval. Private repositories then get a runner on this Mac automatically.
4. Put an issue on the board. Triage analyses it, Code opens a draft pull request, and the Build and Test workflows verify it before the pull request is marked ready for review.

## Safety

- Agents run in Claude Code's sandbox with a path guard.
- Agents never merge, close or assign.
- Workflow changes need your approval.
- One runner per private repository; none for public ones.

## Building from source

```sh
xcodebuild -project ProjectManager.xcodeproj -scheme ProjectManager -destination 'platform=macOS' build
```

## License

TBD
