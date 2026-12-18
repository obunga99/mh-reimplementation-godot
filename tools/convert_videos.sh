#!/usr/bin/env bash
# Convert every .bik file under the given root folder into an .ogv next to it.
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
while IFS= read -r bik; do
	base="${bik%.bik}"
	out="${base}.ogv"
	found=1
	echo "Converting: $bik -> $out"
	"$FFMPEG" -hide_banner -loglevel error -nostdin -y -i "$bik" -c:v libtheora -q:v 7 -c:a libvorbis "$out" < /dev/null
done < <(find "$ROOT" -type f -name '*.bik' | LC_ALL=C sort)

if [ "$found" -eq 0 ]; then
	echo "No .bik files found in $ROOT"
fi
