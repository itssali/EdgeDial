#!/bin/bash
# Redraws docs/demo.gif, the animation at the top of the README.
# Needs ffmpeg (brew install ffmpeg).
#
# It compiles the app's views together with Tools/demo/main.swift, which draws
# every frame as a PNG, and then ffmpeg joins the frames into a GIF.
set -euo pipefail
cd "$(dirname "$0")/.."

./Tools/fetch-sparkle.sh
SPARKLE="$(ls -d vendor/Sparkle-*/ | sort | tail -n 1)"
SPARKLE="$PWD/${SPARKLE%/}"

OUT="build/demo"
rm -rf "$OUT"
mkdir -p "$OUT/frames"

# Everything except the app's own main.swift, plus the demo's main.swift.
SOURCES=()
for FILE in Sources/*.swift; do
  [[ "$FILE" == "Sources/main.swift" ]] || SOURCES+=("$FILE")
done
swiftc -swift-version 5 -O -target arm64-apple-macos13.0 \
  -F "$SPARKLE" -framework Sparkle -Xlinker -rpath -Xlinker "$SPARKLE" \
  "${SOURCES[@]}" Tools/demo/main.swift -o "$OUT/demo"

"$OUT/demo" "$OUT/frames"

# Two passes: first pick the best 256 colours for these frames, then use them.
# The dithering hides the colour steps in the wallpaper gradient.
FILTER="fps=20,scale=760:-1:flags=lanczos"
ffmpeg -loglevel error -y -framerate 20 -i "$OUT/frames/frame-%04d.png" \
  -vf "$FILTER,palettegen=max_colors=256:stats_mode=diff" "$OUT/palette.png"
ffmpeg -loglevel error -y -framerate 20 -i "$OUT/frames/frame-%04d.png" -i "$OUT/palette.png" \
  -lavfi "$FILTER [x]; [x][1:v] paletteuse=dither=sierra2_4a:diff_mode=rectangle" \
  -loop 0 docs/demo.gif
echo "Wrote docs/demo.gif ($(du -h docs/demo.gif | cut -f1))"
