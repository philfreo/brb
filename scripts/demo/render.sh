#!/bin/bash
# Renders docs/plugguard-demo.mp4 (with sound) and docs/demo.gif (silent preview for the README).
# Needs python3 with Pillow and numpy, ffmpeg, and DejaVu fonts (edit the font paths in scene.py on macOS).
set -euo pipefail
cd "$(dirname "$0")/../.."
TMP="$(mktemp -d)"
python3 scripts/demo/audio.py "$TMP/audio.wav"
python3 scripts/demo/scene.py docs/screenshots/alarm-screen.png docs/screenshots/menu.png \
  | ffmpeg -loglevel error -y -f rawvideo -pix_fmt rgb24 -s 1280x720 -r 24 -i - -i "$TMP/audio.wav" \
      -c:v libx264 -preset slow -crf 24 -pix_fmt yuv420p -tune animation -c:a aac -b:a 128k \
      -movflags +faststart -shortest docs/plugguard-demo.mp4
ffmpeg -loglevel error -y -i docs/plugguard-demo.mp4 -vf "fps=10,scale=560:-1:flags=lanczos,split[a][b];[a]palettegen=max_colors=128:stats_mode=diff[p];[b][p]paletteuse=dither=bayer:bayer_scale=4:diff_mode=rectangle" docs/demo.gif
rm -rf "$TMP"
echo "Wrote docs/plugguard-demo.mp4 and docs/demo.gif"
