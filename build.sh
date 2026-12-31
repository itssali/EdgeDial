#!/bin/bash
# Builds EdgeDial.app into ./build and signs it.
#   ./build.sh            build only
#   ./build.sh install    build, copy to /Applications, relaunch
#
# Signing: ad-hoc by default, which is enough to run the app. To sign with your
# own certificate (macOS then keeps "Launch at login" attached across
# rebuilds), set EDGEDIAL_IDENTITY, or put the certificate's name or SHA-1 in a
# file named .signing-identity next to this script.
#
# Version: the number in Info.plist. EDGEDIAL_VERSION=1.2 ./build.sh writes 1.2
# into the built app instead (the release build does this from the git tag).
#
# Updates: the app links Sparkle, which is not in this repository. The first
# build downloads it into ./vendor (see Tools/fetch-sparkle.sh).
set -euo pipefail
cd "$(dirname "$0")"

APP="build/EdgeDial.app"

./Tools/fetch-sparkle.sh
SPARKLE="$(ls -d vendor/Sparkle-*/ | sort | tail -n 1)"
SPARKLE="${SPARKLE%/}"

IDENTITY="${EDGEDIAL_IDENTITY:-}"
if [[ -z "$IDENTITY" && -f .signing-identity ]]; then
  IDENTITY="$(head -n 1 .signing-identity)"
fi
IDENTITY="${IDENTITY:--}"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$APP/Contents/Frameworks"
cp Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
if [[ -n "${EDGEDIAL_VERSION:-}" ]]; then
  # Both keys get the same number. Sparkle compares CFBundleVersion to decide
  # whether a release is newer than the copy that is running.
  /usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $EDGEDIAL_VERSION" \
    -c "Set :CFBundleVersion $EDGEDIAL_VERSION" "$APP/Contents/Info.plist"
fi

swiftc -swift-version 5 -O \
  -target arm64-apple-macos13.0 \
  -F "$SPARKLE" -framework Sparkle \
  -Xlinker -rpath -Xlinker @executable_path/../Frameworks \
  Sources/*.swift \
  -o "$APP/Contents/MacOS/EdgeDial"

# Sparkle goes inside the app. Its helper programs are signed first, then the
# framework, then the app, because each signature covers what is inside it.
FRAMEWORK="$APP/Contents/Frameworks/Sparkle.framework"
ditto "$SPARKLE/Sparkle.framework" "$FRAMEWORK"
for PART in XPCServices/Installer.xpc XPCServices/Downloader.xpc Autoupdate Updater.app; do
  codesign --force --sign "$IDENTITY" --preserve-metadata=entitlements \
    "$FRAMEWORK/Versions/B/$PART"
done
codesign --force --sign "$IDENTITY" "$FRAMEWORK"
codesign --force --sign "$IDENTITY" "$APP"
echo "Built $APP"

if [[ "${1:-}" == "install" ]]; then
  osascript -e 'tell application id "info.alinasser.EdgeDial" to quit' >/dev/null 2>&1 || true
  sleep 1
  rm -rf /Applications/EdgeDial.app
  cp -R "$APP" /Applications/EdgeDial.app
  open /Applications/EdgeDial.app
  echo "Installed and launched /Applications/EdgeDial.app"
fi
