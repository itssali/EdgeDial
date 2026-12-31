#!/bin/bash
# Downloads Sparkle (the update framework) into ./vendor, once.
# build.sh runs this by itself when the framework is missing.
#
# The version and its checksum are fixed here, so everyone builds against the
# same file. To move to a newer Sparkle: change both lines, delete ./vendor,
# build, and test an update (see CONTRIBUTING.md).
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="2.11.2"
SHA256="5bf1bedbee125ed4de7fa2499969976ba5bd8e2a5bd0c2e3a6ad8757178ac528"

DIR="vendor/Sparkle-$VERSION"
ARCHIVE="vendor/Sparkle-$VERSION.tar.xz"
URL="https://github.com/sparkle-project/Sparkle/releases/download/$VERSION/Sparkle-$VERSION.tar.xz"

if [[ -d "$DIR/Sparkle.framework" ]]; then
  exit 0
fi

mkdir -p vendor
if [[ ! -f "$ARCHIVE" ]]; then
  echo "Downloading Sparkle $VERSION (about 16 MB)..."
  curl --fail --location --silent --show-error --output "$ARCHIVE" "$URL"
fi

ACTUAL="$(shasum -a 256 "$ARCHIVE" | cut -d ' ' -f 1)"
if [[ "$ACTUAL" != "$SHA256" ]]; then
  echo "Sparkle download does not match the expected checksum." >&2
  echo "  expected $SHA256" >&2
  echo "  got      $ACTUAL" >&2
  echo "Delete $ARCHIVE and try again." >&2
  exit 1
fi

rm -rf "$DIR"
mkdir -p "$DIR"
tar -xJf "$ARCHIVE" -C "$DIR"
echo "Sparkle $VERSION is in $DIR"
