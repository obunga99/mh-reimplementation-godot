#!/usr/bin/env bash
# Convert every .bik file in the given root folder into an .ogv next to it.
# Usage: tools/convert_videos.sh [root]
# The root defaults to ~/Manhunt (the game's user data folder on Linux).
set -euo pipefail

ROOT="${1:-$HOME/Manhunt}"
FFMPEG="${FFMPEG:-ffmpeg}"

if [ ! -d "$ROOT" ]; then
	echo "Folder not found: $ROOT" >&2
	exit 1
fi

found=0
for bik in "$ROOT"/*.bik; do
	[ -e "$bik" ] || continue
	base="${bik%.bik}"
	out="${base}.ogv"
	found=1
	echo "Converting: $bik -> $out"
	"$FFMPEG" -hide_banner -loglevel error -i "$bik" -c:v libtheora -q:v 7 -c:a libvorbis "$out"
done

if [ "$found" -eq 0 ]; then
	echo "No .bik files found in $ROOT"
fi
