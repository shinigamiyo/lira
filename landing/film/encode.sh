#!/bin/sh
set -eu
cd "$(dirname "$0")"
ffmpeg="${FFMPEG:-ffmpeg}"
target=../public/media
frames=$(node -p 'const t=require("./timeline.json"); Math.round(t.length*t.fps)')
fps=$(node -p 'require("./timeline.json").fps')
test -f "renders/master/$(printf '%04d' "$((frames-1))").jpg"
encode() {
  "$ffmpeg" -nostdin -hide_banner -loglevel error -threads 2 -framerate "$fps" -i renders/master/%04d.jpg -frames:v "$frames" -an -filter_threads 1 -vf "scale=$1:out_color_matrix=bt709:out_range=tv:flags=lanczos,format=yuv420p" -c:v libx264 -colorspace bt709 -color_trc bt709 -color_primaries bt709 -threads 2 -g 30 -preset medium -crf "$2" -movflags +faststart -y "$3"
}
encode 1440:810 22 "$target/lira-mac.mp4"
encode 960:540 23 "$target/lira-small.mp4"
if [ -n "${MASTER:-}" ]; then encode 1600:900 18 "$MASTER"; fi
node posters.mjs
