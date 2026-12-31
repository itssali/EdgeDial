#!/bin/bash
# Publishes a new version of EdgeDial. Only the maintainer can run this: it
# needs push rights and the private update key in the login Keychain.
#
#   Tools/release.sh 1.2
#
# Before running: add a "## 1.2" section to CHANGELOG.md and commit everything.
#
# What it does:
#   1. Writes the version into Info.plist, commits, tags v1.2 and pushes.
#   2. Waits while GitHub Actions builds the app and publishes the release.
#   3. Downloads the released zip and checks it is the right version.
#   4. Signs the zip with the private key (Sparkle's sign_update).
#   5. Adds the release to appcast.xml and pushes it. From that moment
#      installed copies of EdgeDial see the update.
#
# If it stops after step 1, run it again with the same version: it sees that
# the tag exists and carries on from step 2.
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="${1:-}"
if [[ ! "$VERSION" =~ ^[0-9]+(\.[0-9]+){1,2}$ ]]; then
  echo "Usage: Tools/release.sh <version>, for example Tools/release.sh 1.2" >&2
  exit 1
fi
TAG="v$VERSION"
REPO="itssali/EdgeDial"

# Use the login saved by `gh auth login`, not a GITHUB_TOKEN variable, which
# may not be allowed to change workflow files or releases.
gh() { env -u GITHUB_TOKEN gh "$@"; }
push() {
  env -u GITHUB_TOKEN git -c credential.helper= \
    -c credential.helper='!gh auth git-credential' push "$@"
}
stop() { echo "release.sh: $1" >&2; exit 1; }

./Tools/fetch-sparkle.sh
SPARKLE="$(ls -d vendor/Sparkle-*/ | sort | tail -n 1)"

[[ "$(git branch --show-current)" == "main" ]] || stop "switch to the main branch first."
[[ -z "$(git status --porcelain)" ]] || stop "commit or discard your changes first."
[[ -n "$(Tools/changelog-section.sh "$VERSION")" ]] || stop "CHANGELOG.md has no \"## $VERSION\" section."
if grep -q "<sparkle:version>$VERSION</sparkle:version>" appcast.xml; then
  stop "appcast.xml already lists $VERSION. Nothing to do."
fi

# 1. Version, commit, tag, push (skipped when the tag already exists).
if git rev-parse --quiet --verify "refs/tags/$TAG" >/dev/null; then
  echo "Tag $TAG already exists, carrying on with the update feed."
else
  /usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $VERSION" \
    -c "Set :CFBundleVersion $VERSION" Info.plist
  if [[ -n "$(git status --porcelain Info.plist)" ]]; then
    git commit --quiet -m "Release $VERSION" Info.plist
  fi
  git tag "$TAG"
  push origin main "$TAG"
fi

# 2. Wait for the release build of this tag.
echo "Waiting for GitHub Actions to build $TAG..."
RUN=""
for _ in $(seq 1 30); do
  RUN="$(gh run list --repo "$REPO" --branch "$TAG" --event push --limit 1 \
    --json databaseId --jq '.[0].databaseId // empty')"
  [[ -n "$RUN" ]] && break
  sleep 4
done
[[ -n "$RUN" ]] || stop "no build started for $TAG. Look at the Actions tab."
gh run watch "$RUN" --repo "$REPO" --exit-status >/dev/null \
  || stop "the build for $TAG failed. Look at the Actions tab."

# 3. Download the zip that was released and check what is inside.
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
gh release download "$TAG" --repo "$REPO" --pattern EdgeDial.zip --dir "$WORK"
ditto -x -k "$WORK/EdgeDial.zip" "$WORK/unzipped"
BUILT="$(/usr/libexec/PlistBuddy -c "Print :CFBundleVersion" "$WORK/unzipped/EdgeDial.app/Contents/Info.plist")"
[[ "$BUILT" == "$VERSION" ]] || stop "the released app says version $BUILT, expected $VERSION."
codesign --verify --deep --strict "$WORK/unzipped/EdgeDial.app" \
  || stop "the released app's signature does not verify."

# 4. Sign the zip. The private key is read from the login Keychain.
SIGNATURE="$("$SPARKLE/bin/sign_update" -p "$WORK/EdgeDial.zip")"
LENGTH="$(stat -f %z "$WORK/EdgeDial.zip")"
[[ -n "$SIGNATURE" ]] || stop "sign_update gave no signature."

# 5. Add the release to appcast.xml, right under the marker line.
# The notes are the CHANGELOG lines of this version as an HTML list.
NOTES="$(Tools/changelog-section.sh "$VERSION" \
  | sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g' \
  | sed -n -e 's|^- \(.*\)$|          <li>\1</li>|p')"
ITEM="$WORK/item.xml"
cat > "$ITEM" <<EOF
    <item>
      <title>EdgeDial $VERSION</title>
      <pubDate>$(LC_ALL=C date -u "+%a, %d %b %Y %H:%M:%S +0000")</pubDate>
      <link>https://github.com/$REPO/releases/tag/$TAG</link>
      <sparkle:version>$VERSION</sparkle:version>
      <sparkle:shortVersionString>$VERSION</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>13.0</sparkle:minimumSystemVersion>
      <description><![CDATA[
        <ul>
$NOTES
        </ul>
      ]]></description>
      <enclosure url="https://github.com/$REPO/releases/download/$TAG/EdgeDial.zip"
                 length="$LENGTH" type="application/octet-stream"
                 sparkle:edSignature="$SIGNATURE"/>
    </item>
EOF
awk -v item="$ITEM" '
  { print }
  /NEW RELEASES GO BELOW THIS LINE/ { while ((getline line < item) > 0) print line }
' appcast.xml > "$WORK/appcast.xml"
xmllint --noout "$WORK/appcast.xml" || stop "the new appcast.xml is not valid XML. Nothing was changed."
cp "$WORK/appcast.xml" appcast.xml

git commit --quiet -m "Publish the $VERSION update" appcast.xml
push origin main
echo "Done. EdgeDial $VERSION is released and listed in appcast.xml."
