#!/bin/bash
# Prints the part of CHANGELOG.md that belongs to one version.
#   Tools/changelog-section.sh 1.1
# Used for the GitHub release notes and for the notes in the update window.
set -euo pipefail
cd "$(dirname "$0")/.."
VERSION="${1:?Usage: Tools/changelog-section.sh <version>}"

# Print the lines after "## <version>" up to the next "## " heading.
awk -v heading="## $VERSION" '
  $0 == heading { inside = 1; next }
  /^## /        { inside = 0 }
  inside
' CHANGELOG.md | sed -e '/./,$!d'
