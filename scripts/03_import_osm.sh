#!/bin/bash
set -euo pipefail
source /opt/pipeline/scripts/00_env.sh

echo "[03] importing OSM extract into database '$PGDATABASE'"
osm2pgsql --slim --output=pgsql \
    -d "$PGDATABASE" \
    --style "$MAPNIK_DIR/osm2pgsql/opentopomap.style" \
    "$WORK_DIR/bayarea.osm.pbf"
