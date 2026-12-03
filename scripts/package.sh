#!/bin/zsh
# Build a universal (Apple Silicon + Intel) Release and pack it into build/DiskCleaner-<version>.dmg,
# ready to attach to a GitHub release. The app is signed ad hoc, not notarized.
set -euo pipefail
cd "$(dirname "$0")/.."

xcodegen generate --quiet
# Only the filter may fail quietly; `|| exit` is needed because zsh's `set -e` ignores this pipeline.
xcodebuild \
  -project DiskCleaner.xcodeproj \
  -scheme DiskCleaner \
  -configuration Release \
  -derivedDataPath build \
  ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO \
  clean build | { grep -E "error:|BUILD (SUCCEEDED|FAILED)" || true; } || exit $?

APP="build/Build/Products/Release/DiskCleaner.app"
[[ -d "$APP" ]] || { echo "Build failed: $APP not found"; exit 1; }
codesign --verify --deep --strict "$APP"

VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" "$APP/Contents/Info.plist")
DMG="build/DiskCleaner-$VERSION.dmg"

# The disk image shows the app next to a link to /Applications, so installing is one drag.
STAGE=$(mktemp -d)
trap 'rm -rf "$STAGE"' EXIT
ditto "$APP" "$STAGE/DiskCleaner.app"
ln -s /Applications "$STAGE/Applications"

rm -f "$DMG"
hdiutil create -quiet -volname "DiskCleaner $VERSION" -srcfolder "$STAGE" -fs HFS+ -format UDZO "$DMG"
hdiutil verify -quiet "$DMG"

echo "Architectures: $(lipo -archs "$APP/Contents/MacOS/DiskCleaner")"
echo "DMG: $PWD/$DMG ($(du -h "$DMG" | cut -f1))"
echo "SHA-256: $(shasum -a 256 "$DMG" | cut -d' ' -f1)"
