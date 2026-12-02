#!/bin/zsh
# Run the unit tests. Run this before committing a change to any feature.
set -euo pipefail
cd "$(dirname "$0")/.."

xcodegen generate --quiet
xcodebuild \
  -project DiskCleaner.xcodeproj \
  -scheme DiskCleaner \
  -derivedDataPath build \
  test 2>&1 | grep -E "error:|✘|Test run|Suite .* (passed|failed)|TEST (SUCCEEDED|FAILED)|\*\* TEST" || true
