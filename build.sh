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
# Version: EDGEDIAL_VERSION=1.2 ./build.sh writes 1.2 into the built app.
set -euo pipefail
cd "$(dirname "$0")"

APP="build/EdgeDial.app"

IDENTITY="${EDGEDIAL_IDENTITY:-}"
if [[ -z "$IDENTITY" && -f .signing-identity ]]; then
  IDENTITY="$(head -n 1 .signing-identity)"
fi
IDENTITY="${IDENTITY:--}"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
if [[ -n "${EDGEDIAL_VERSION:-}" ]]; then
  /usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $EDGEDIAL_VERSION" \
    "$APP/Contents/Info.plist"
fi

swiftc -swift-version 5 -O \
  -target arm64-apple-macos13.0 \
  Sources/*.swift \
  -o "$APP/Contents/MacOS/EdgeDial"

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
