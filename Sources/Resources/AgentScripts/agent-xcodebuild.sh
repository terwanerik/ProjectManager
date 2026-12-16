#!/bin/zsh
# The agent's only way to build and test. Its shell is sandboxed to its
# worktree, but tests need things the sandbox forbids (pseudo-terminals,
# simulators), so Project Manager lists this script in the sandbox's
# excludedCommands and it runs OUTSIDE the sandbox. Direct xcodebuild is
# denied. Run it from the worktree root.
#
# Because it is unsandboxed it takes a few checked arguments and builds the
# xcodebuild command itself, so nothing else can run through it. It also
# refuses projects with build scripts, build rules or plugins (and scheme
# actions with scripts): those would run outside the sandbox too, and
# workflow and build-script changes need the user's approval.
#
# Usage: agent-xcodebuild.sh build|test
#          [-project X.xcodeproj | -workspace X.xcworkspace]
#          -scheme <Scheme> [-destination <platform=...>]
#          [-testPlan <Plan>] [-only-testing:Target/Suite[/test()]]...
# Paths are relative to the worktree. Without -project/-workspace a Swift
# package in the current folder is built. Prints errors, test counts and
# failures; the full log is build/agent-xcodebuild.log, the result bundle
# build/agent-xcodebuild.xcresult.
set -euo pipefail
export PATH=/opt/homebrew/bin:/usr/bin:/bin

self=$0
usage() {
  sed -n '/^# Usage/,/^# build\//p' "$self" | sed 's/^# \{0,1\}//'
  exit 2
}

action=${1:-}
[[ "$action" == build || "$action" == test ]] || usage
shift

name='^[A-Za-z0-9_][A-Za-z0-9_. -]*$'
proj_re='^[A-Za-z0-9_][A-Za-z0-9_. /-]*\.(xcodeproj|xcworkspace)$'
dest='^platform=(macOS|iOS Simulator,name=[A-Za-z0-9_ ().-]+)$'
only='^[A-Za-z0-9_]+(/[A-Za-z0-9_]+(\(([A-Za-z0-9_]+:)*\))?)*$'
args=()
scheme=
while (( $# )); do
  a=$1; shift
  case "$a" in
    -project|-workspace|-scheme|-testPlan|-destination)
      (( $# )) || { echo "missing value for $a"; exit 2; }
      v=$1; shift
      case "$a" in
        -project|-workspace)
          [[ "$v" =~ $proj_re && "$v" != *..* ]] || {
            echo "rejected $a: $v"; exit 2; } ;;
        -destination) [[ "$v" =~ $dest ]] || {
            echo "rejected $a: $v"; exit 2; } ;;
        *) [[ "$v" =~ $name ]] || { echo "rejected $a: $v"; exit 2; }
           [[ "$a" == -scheme ]] && scheme=$v ;;
      esac
      args+=("$a" "$v") ;;
    -only-testing:*)
      [[ "${a#-only-testing:}" =~ $only ]] || {
        echo "rejected argument: $a"; exit 2; }
      args+=("$a") ;;
    *) echo "rejected argument: $a"; exit 2 ;;
  esac
done
[[ -n "$scheme" ]] || { echo "-scheme is required"; exit 2; }

# Build scripts, rules and plugins would run outside the sandbox too: refuse
# them in every project below here (a workspace may reference any), in
# scheme actions, and in Package.swift. Conservative on purpose.
refuse() {
  echo "$1 declares build scripts, rules or plugins; not running them" \
    "outside the sandbox. Ask the user."
  exit 3
}
while IFS= read -r proj; do
  if [[ -f "$proj/project.pbxproj" ]] && grep -qiE \
      'PBXShellScriptBuildPhase|PBXBuildRule|plugin' \
      "$proj/project.pbxproj"; then
    refuse "$proj/project.pbxproj"
  fi
  if [[ -f "$proj/project.xcproj" ]] && grep -qiE \
      'script|build-rule|plugin' "$proj/project.xcproj"; then
    refuse "$proj/project.xcproj"
  fi
done < <(find . -maxdepth 3 -name '*.xcodeproj' -not -path './build/*')
while IFS= read -r file; do
  if grep -qiE 'ShellScriptActionContent|scriptText' "$file"; then
    refuse "$file"
  fi
done < <(find . -maxdepth 6 -name '*.xcscheme' -not -path './build/*')
if [[ -f Package.swift ]] && grep -qE '\.plugin\(|plugins:' Package.swift; then
  refuse "Package.swift"
fi

mkdir -p build
log=build/agent-xcodebuild.log
bundle=build/agent-xcodebuild.xcresult
rm -rf "$bundle"
set +e
xcodebuild "${args[@]}" \
  -resultBundlePath "$bundle" -quiet "$action" > "$log" 2>&1
code=$?
set -e
{ grep -E 'error:|failed|Failing tests|\*\* (BUILD|TEST)' "$log" || true; } \
  | head -40
echo "xcodebuild exit $code (full log: $PWD/$log)"
# -quiet hides every test line: report counts and failures from the bundle.
if [[ "$action" == test && -d "$bundle" ]] && summary=$(
  xcrun xcresulttool get test-results summary --path "$bundle" 2> /dev/null
); then
  print -r -- "$summary" | jq -r '
    "tests: \(.passedTests) passed, \(.failedTests) failed,"
      + " \(.skippedTests) skipped",
    (.testFailures[:20][]
      | "FAIL \(.testIdentifierString): \(.failureText[:300])")'
  total=$(print -r -- "$summary" \
    | jq '.passedTests + .failedTests + .skippedTests')
  if (( code == 0 && total == 0 )); then
    echo "no tests ran: check the test IDs"
    exit 1
  fi
fi
exit $code
