#!/bin/bash
set -euo pipefail
source /opt/pipeline/scripts/00_env.sh
cd "$WORK_DIR"

if [ ! -f california-latest.osm.pbf ]; then
    echo "[02] downloading California extract from Geofabrik"
    curl -fL -o california-latest.osm.pbf \
        "https://download.geofabrik.de/north-america/us/california-latest.osm.pbf"
fi

echo "[02] clipping to bbox $BBOX_WEST,$BBOX_SOUTH,$BBOX_EAST,$BBOX_NORTH"
# --strategy simple keeps memory low (no tracking of incomplete
# relations/ways outside the bbox) — the default "complete_ways" strategy
# OOM-killed on a 2GB VM against the 1.2GB California file. Simple can leave
# a way that crosses the bbox edge clipped rather than complete, which is a
# fine tradeoff for a rendered image (vs. a routable/analysis extract).
osmium extract --strategy simple \
    -b "$BBOX_WEST,$BBOX_SOUTH,$BBOX_EAST,$BBOX_NORTH" \
    california-latest.osm.pbf \
    -o bayarea.osm.pbf --overwrite
