#!/bin/zsh
# Build DiskCleaner (Release). Pass --install to copy the app into /Applications.
set -euo pipefail
cd "$(dirname "$0")/.."

xcodegen generate --quiet
xcodebuild \
  -project DiskCleaner.xcodeproj \
  -scheme DiskCleaner \
  -configuration Release \
  -derivedDataPath build \
  build | grep -E "error:|warning:|BUILD (SUCCEEDED|FAILED)" || true

APP="build/Build/Products/Release/DiskCleaner.app"
[[ -d "$APP" ]] || { echo "Build lỗi, không thấy $APP"; exit 1; }
echo "App: $PWD/$APP"

if [[ "${1:-}" == "--install" ]]; then
  rm -rf /Applications/DiskCleaner.app
  ditto "$APP" /Applications/DiskCleaner.app
  echo "Đã cài vào /Applications/DiskCleaner.app"
fi
