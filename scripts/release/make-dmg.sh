#!/bin/bash
# Usage: make-dmg.sh <path/to/ProjectManager.app> <version> <outdir>
# Run from the repository root (the Release/ paths are relative to it).
#
# Built on Linux, like Mozilla's Firefox DMGs: an HFS+ image filled with the
# app, an Applications link and the background, then compressed to a DMG.
# The Finder window layout comes from Release/dmg-DS_Store. After changing the
# background or window, regenerate it on a Mac with capture-dmg-layout.sh.
# Needs mkfs.hfsplus (hfsprogs), hfsplus and dmg (mozilla/libdmg-hfsplus).
set -euo pipefail

APP="$1"; VERSION="$2"; OUTDIR="$3"

for tool in mkfs.hfsplus hfsplus dmg; do
  command -v "$tool" >/dev/null || {
    echo "error: $tool not found on PATH" >&2; exit 1
  }
done

mkdir -p "$OUTDIR"
DMG="$OUTDIR/ProjectManager-$VERSION.dmg"
rm -f "$DMG"

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
STAGE="$WORK/stage"
IMG="$WORK/image.hfs"

mkdir "$STAGE"
cp -a "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
mkdir "$STAGE/.background"
cp Release/dmg-background.tiff "$STAGE/.background/"
cp Release/dmg-DS_Store "$STAGE/.DS_Store"

KB="$(du -sk "$STAGE" | cut -f1)"
truncate -s "$((KB * 12 / 10 + 8192))K" "$IMG"
mkfs.hfsplus -v "Project Manager" "$IMG" >/dev/null
hfsplus -s clone_link -m no "$IMG" addall "$STAGE"
dmg build "$IMG" "$DMG"
echo "$DMG"
