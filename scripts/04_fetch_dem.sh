#!/bin/bash
set -euo pipefail
source /opt/pipeline/scripts/00_env.sh
mkdir -p "$WORK_DIR/hgt"
cd "$WORK_DIR/hgt"

# Void-filled SRTM 1-arcsecond tiles, AWS Open Data (Mapzen "Skadi" format),
# no auth required: https://registry.opendata.aws/terrain-tiles/
python3 - "$BBOX_WEST" "$BBOX_SOUTH" "$BBOX_EAST" "$BBOX_NORTH" <<'PY' > tiles.txt
import sys, math
west, south, east, north = map(float, sys.argv[1:5])
for lat in range(math.floor(south), math.floor(north) + 1):
    for lon in range(math.floor(west), math.floor(east) + 1):
        ns = "N" if lat >= 0 else "S"
        ew = "E" if lon >= 0 else "W"
        name = f"{ns}{abs(lat):02d}{ew}{abs(lon):03d}"
        print(name)
PY

while read -r tile; do
    dir="${tile:0:3}"
    out="${tile}.hgt.gz"
    if [ -f "$tile.hgt" ]; then
        continue
    fi
    echo "[04] fetching $tile"
    curl -fL -o "$out" "https://s3.amazonaws.com/elevation-tiles-prod/skadi/${dir}/${tile}.hgt.gz"
    gunzip "$out"
done < tiles.txt
