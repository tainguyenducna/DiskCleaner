#!/bin/zsh
# Build DiskCleaner (Release). Pass --install to copy the app into /Applications.
set -euo pipefail
cd "$(dirname "$0")/.."

xcodegen generate --quiet
# Only the filter may fail quietly. A failing build stops the script here, so a stale app left in
# build/ by an earlier build is never installed; `|| exit` is needed because zsh's `set -e`
# ignores this pipeline.
xcodebuild \
  -project DiskCleaner.xcodeproj \
  -scheme DiskCleaner \
  -configuration Release \
  -derivedDataPath build \
  build | { grep -E "error:|warning:|BUILD (SUCCEEDED|FAILED)" || true; } || exit $?

APP="build/Build/Products/Release/DiskCleaner.app"
[[ -d "$APP" ]] || { echo "Build lỗi, không thấy $APP"; exit 1; }
echo "App: $PWD/$APP"

if [[ "${1:-}" == "--install" ]]; then
  rm -rf /Applications/DiskCleaner.app
  ditto "$APP" /Applications/DiskCleaner.app
  echo "Đã cài vào /Applications/DiskCleaner.app"
fi
