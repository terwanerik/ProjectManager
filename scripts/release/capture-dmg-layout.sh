#!/bin/bash
# Regenerates Release/dmg-DS_Store, the Finder window layout make-dmg.sh uses.
# macOS only; needs `brew install create-dmg`. Run from the repository root.
# create-dmg drives Finder, so a Finder window opens briefly.
set -euo pipefail

WORK="$(mktemp -d)"
MOUNT="$WORK/mount"
cleanup() {
  hdiutil detach "$MOUNT" -quiet 2>/dev/null || true
  rm -rf "$WORK"
}
trap cleanup EXIT

mkdir -p "$WORK/src/ProjectManager.app/Contents"

# create-dmg exits 2 when it only skips optional signing: that is success.
status=0
create-dmg \
  --volname "Project Manager" \
  --background "Release/dmg-background.tiff" \
  --window-size 640 400 \
  --icon-size 128 \
  --icon "ProjectManager.app" 170 200 \
  --app-drop-link 470 200 \
  --hide-extension "ProjectManager.app" \
  "$WORK/layout.dmg" "$WORK/src/ProjectManager.app" || status=$?
[ "$status" -eq 0 ] || [ "$status" -eq 2 ] || exit "$status"

mkdir "$MOUNT"
hdiutil attach "$WORK/layout.dmg" -readonly -nobrowse -mountpoint "$MOUNT" -quiet
cp "$MOUNT/.DS_Store" Release/dmg-DS_Store
echo "Wrote Release/dmg-DS_Store"
