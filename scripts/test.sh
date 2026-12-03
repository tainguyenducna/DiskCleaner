#!/bin/zsh
# Run the unit tests. Run this before committing a change to any feature.
set -euo pipefail
cd "$(dirname "$0")/.."

xcodegen generate --quiet
# Only the filter may fail quietly. A failing xcodebuild (failed tests, compile errors) stops the
# script with its exit code; `|| exit` is needed because zsh's `set -e` ignores this pipeline.
xcodebuild \
  -project DiskCleaner.xcodeproj \
  -scheme DiskCleaner \
  -derivedDataPath build \
  test 2>&1 | { grep -E "error:|✘|Test run|Suite .* (passed|failed)|TEST (SUCCEEDED|FAILED)|\*\* TEST" || true; } || exit $?
