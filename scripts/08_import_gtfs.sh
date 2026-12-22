#!/bin/bash
# Bus route shapes from the 511.org regional GTFS feed (all Bay Area
# operators in one download). Needs a free API token from
# https://511.org/open-data/token -- pass it as GTFS_511_TOKEN in the
# environment (never commit it to a file in this repo). If it's not set,
# this step is skipped so the rest of the pipeline still works without it.
set -euo pipefail
source /opt/pipeline/scripts/00_env.sh

if [ -z "${GTFS_511_TOKEN:-}" ]; then
    echo "[08] GTFS_511_TOKEN not set, skipping bus route import"
    echo "[08] get a free token at https://511.org/open-data/token and pass it as -e GTFS_511_TOKEN=... to re-enable"
    exit 0
fi

cd "$WORK_DIR"

if [ ! -f gtfs_regional.zip ]; then
    echo "[08] downloading 511.org regional GTFS feed"
    curl -fL -o gtfs_regional.zip "https://api.511.org/transit/datafeeds?api_key=${GTFS_511_TOKEN}&operator_id=RG"
fi

if [ ! -d gtfs_regional ]; then
    mkdir -p gtfs_regional
    unzip -q -o gtfs_regional.zip -d gtfs_regional
fi

echo "[08] converting bus route shapes to GeoJSON (bbox-filtered)"
python3 /opt/pipeline/scripts/gtfs_to_geojson.py \
    --gtfs-dir gtfs_regional \
    --out gtfs_bus_routes.geojson \
    --route-types 3

echo "[08] importing into database '$PGDATABASE'"
ogr2ogr -f PostgreSQL "PG:dbname=$PGDATABASE" gtfs_bus_routes.geojson \
    -nln gtfs_bus_routes -a_srs EPSG:4326 -t_srs EPSG:3857 -overwrite -lco GEOMETRY_NAME=way
