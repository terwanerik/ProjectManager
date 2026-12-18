#!/bin/bash
# Usage: make-dmg.sh <path/to/Project Manager.app> <version> <outdir>
# Run from the repository root (the background path is relative to it).
set -euo pipefail

APP="$1"; VERSION="$2"; OUTDIR="$3"
mkdir -p "$OUTDIR"
DMG="$OUTDIR/ProjectManager-$VERSION.dmg"
rm -f "$DMG"

# create-dmg exits 2 when it only skips optional signing: that is success.
status=0
create-dmg \
  --volname "Project Manager" \
  --background "Release/dmg-background.tiff" \
  --window-size 640 400 \
  --icon-size 128 \
  --icon "$(basename "$APP")" 170 200 \
  --app-drop-link 470 200 \
  --hide-extension "$(basename "$APP")" \
  "$DMG" "$APP" || status=$?
[ "$status" -eq 0 ] || [ "$status" -eq 2 ] || exit "$status"
echo "$DMG"
