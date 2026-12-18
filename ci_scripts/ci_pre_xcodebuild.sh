#!/bin/sh
# Xcode Cloud: stamp the tag's version and the build number into the project.
set -euo pipefail

[ -n "${CI_TAG:-}" ] || { echo "No CI_TAG, leaving versions as they are."; exit 0; }

if ! printf '%s' "$CI_TAG" | grep -Eq '^v[0-9]+(\.[0-9]+){1,2}$'; then
  echo "error: CI_TAG '$CI_TAG' does not match vX.Y or vX.Y.Z" >&2
  exit 1
fi
: "${CI_BUILD_NUMBER:?CI_BUILD_NUMBER is required}"

PROJECT="${CI_PRIMARY_REPOSITORY_PATH:-$(cd "$(dirname "$0")/.." && pwd)}/ProjectManager.xcodeproj/project.xcproj"
VERSION="${CI_TAG#v}"

sed -i '' -E "s/(\"MARKETING_VERSION\": \")[^\"]*(\")/\1${VERSION}\2/" "$PROJECT"
sed -i '' -E "s/(\"CURRENT_PROJECT_VERSION\": \")[^\"]*(\")/\1${CI_BUILD_NUMBER}\2/" "$PROJECT"
echo "Set MARKETING_VERSION=$VERSION CURRENT_PROJECT_VERSION=$CI_BUILD_NUMBER"
