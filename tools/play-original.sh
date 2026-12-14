#!/bin/sh
# Launch the original 1995 game in DOSBox-X. Run from anywhere.
cd "$(dirname "$0")/.." || exit 1
[ -d original/drive_c ] || { echo "original/drive_c missing: see README"; exit 1; }
exec dosbox-x -conf tools/dosbox-x.conf "$@"
