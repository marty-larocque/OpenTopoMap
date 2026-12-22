#!/bin/bash
# Secure bike-parking facilities scraped from the two operators' own sites
# (see 08b_fetch_secure_bike_parking.py for the sources and why OSM is not
# used for the branded classes). No API token needed; both are public pages.
#
# Network failures are non-fatal: the rest of the pipeline still renders, the
# brand layer just falls back to whatever is already in the table from a
# previous run (or is empty on a first run).
set -euo pipefail
source /opt/pipeline/scripts/00_env.sh

cd "$WORK_DIR"

echo "[08b] fetching BikeLink + Bike Hub facilities"
if ! python3 /opt/pipeline/scripts/08b_fetch_secure_bike_parking.py \
        --out secure_bike_parking.geojson; then
    echo "[08b] WARNING: fetch failed (network, or one of the two sites changed shape)."
    echo "[08b] leaving any previously-imported data in place and continuing."
    exit 0
fi

echo "[08b] importing into database '$PGDATABASE'"
ogr2ogr -f PostgreSQL "PG:dbname=$PGDATABASE" secure_bike_parking.geojson \
    -nln secure_bike_parking_ext -a_srs EPSG:4326 -t_srs EPSG:3857 \
    -overwrite -lco GEOMETRY_NAME=way
