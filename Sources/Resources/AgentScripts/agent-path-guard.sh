#!/bin/zsh
# PreToolUse hook for the agent: file tools (Read, Edit, Write, Glob,
# Grep, ...) may only touch the agent's worktree and Claude's own session and
# temp folders. Bash is held to the same folders by the sandbox
# (SandboxSettings); this covers the tools it doesn't.
# Usage: agent-path-guard.sh <worktree>   (hook JSON on stdin)

worktree=${1:A}

deny() {  # $1: reason. Fail closed.
  print -r -- '{"hookSpecificOutput":{"hookEventName":"PreToolUse",'\
'"permissionDecision":"deny","permissionDecisionReason":"'"$1"'"}}'
  exit 0
}

command -v jq >/dev/null 2>&1 || deny "jq missing"
input=$(cat)
cwd=$(jq -r '.cwd // empty' <<< "$input")
p=$(jq -r '.tool_input | .file_path // .notebook_path // .path // empty' \
  <<< "$input")
if [[ -z "$p" ]]; then
  # A tool with a path key but an empty value, or unparsable input: deny.
  jq -e '.tool_input | has("file_path") or has("notebook_path")
    or has("path")' <<< "$input" >/dev/null 2>&1 \
    && deny "empty path"
  [[ -z "$input" ]] || jq -e . <<< "$input" >/dev/null 2>&1 \
    || deny "unreadable hook input"
  exit 0  # no path: Glob/Grep search the cwd, the worktree
fi
[[ "$p" == /* ]] || p="${cwd:-$worktree}/$p"
[[ "$p" == "~"* ]] && p="$HOME${p#\~}"
p=${p:A}  # absolute, symlinks and .. resolved

allowed=(
  "$worktree"
  "$HOME/.claude/projects/${worktree//[^A-Za-z0-9]/-}"
  "/private/tmp/claude-$UID"
)
for a in $allowed; do
  [[ "$p" == "$a" || "$p" == "$a"/* ]] && exit 0
done

jq -n --arg p "$p" --arg w "$worktree" '{hookSpecificOutput: {
  hookEventName: "PreToolUse", permissionDecision: "deny",
  permissionDecisionReason: ("The agent may only use its own folder ("
    + $w + "). Blocked: " + $p)}}'
