#!/bin/bash
# Builds TokenTach.app (and TokenTach.zip) in dist/. Needs a Mac with Xcode or the Xcode Command Line Tools.
#
# Signing: with no settings, the app gets an ad-hoc signature (it runs on this Mac; downloaded copies need
# "Open Anyway" once in System Settings > Privacy & Security). To sign with an Apple Developer ID and notarize, set:
#   SIGN_IDENTITY   "Developer ID Application: Your Name (TEAMID)"
#   NOTARY_PROFILE  a keychain profile made with: xcrun notarytool store-credentials
set -euo pipefail
cd "$(dirname "$0")/.."
VERSION=$(cat VERSION)
BUILD=${BUILD_NUMBER:-$(git rev-list --count HEAD 2>/dev/null || echo 1)}
APP=dist/TokenTach.app

# Universal binary when the toolchain can build both architectures, else this Mac's own.
if swift build --package-path mac -c release --arch arm64 --arch x86_64 >/dev/null 2>&1; then
  BIN=$(swift build --package-path mac -c release --arch arm64 --arch x86_64 --show-bin-path)/TokenTach
else
  swift build --package-path mac -c release
  BIN=$(swift build --package-path mac -c release --show-bin-path)/TokenTach
fi

rm -rf "$APP" dist/TokenTach.zip
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/TokenTach"
cp index.html "$APP/Contents/Resources/index.html"
sed -e "s/__VERSION__/$VERSION/" -e "s/__BUILD__/$BUILD/" mac/Info.plist > "$APP/Contents/Info.plist"

# Icon: every size macOS asks for, from the 1024 px artwork.
ICONSET=$(mktemp -d)/AppIcon.iconset
mkdir -p "$ICONSET"
for s in 16 32 128 256 512; do
  sips -z $s $s mac/Resources/AppIcon.png --out "$ICONSET/icon_${s}x${s}.png" >/dev/null
  sips -z $((s*2)) $((s*2)) mac/Resources/AppIcon.png --out "$ICONSET/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"

if [ -n "${SIGN_IDENTITY:-}" ]; then
  codesign --force --options runtime --timestamp --sign "$SIGN_IDENTITY" "$APP"
else
  codesign --force --sign - "$APP"
fi
codesign --verify --strict "$APP"

ditto -c -k --keepParent "$APP" dist/TokenTach.zip
if [ -n "${SIGN_IDENTITY:-}" ] && [ -n "${NOTARY_PROFILE:-}" ]; then
  xcrun notarytool submit dist/TokenTach.zip --keychain-profile "$NOTARY_PROFILE" --wait
  xcrun stapler staple "$APP"
  rm dist/TokenTach.zip && ditto -c -k --keepParent "$APP" dist/TokenTach.zip
fi
echo "Built $APP ($VERSION, build $BUILD)"
