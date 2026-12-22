#!/bin/bash
set -euo pipefail
source /opt/pipeline/scripts/00_env.sh
cd "$WORK_DIR"

# Upstream OpenTopoMap uses phyghtmap (OSM-PBF contour generator) here, but
# it's a barely-maintained tool with multiple GDAL-3/numpy incompatibilities
# on a modern stack. We only need contour geometry + elevation, no OSM tags,
# so gdal_contour (part of gdal-bin, actively maintained) does the same job
# directly from the DEM, more simply and robustly.
echo "[06] generating contour lines (10m interval) with gdal_contour"
rm -f contours.*
gdal_contour -a ele -i 10 warp.tif contours.shp

echo "[06] importing into database '$CONTOURS_DB'"
ogr2ogr -f PostgreSQL "PG:dbname=$CONTOURS_DB" contours.shp \
    -nln contours_raw -a_srs EPSG:3857 -overwrite -lco GEOMETRY_NAME=way

# opentopomap.xml expects a bare "contours(way, ele)" table/view.
psql -d "$CONTOURS_DB" -c \
    "CREATE OR REPLACE VIEW contours AS SELECT way, ele::int4 AS ele FROM contours_raw;"
