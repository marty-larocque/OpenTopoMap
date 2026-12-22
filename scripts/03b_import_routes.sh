#!/bin/bash
# Flex-backend osm2pgsql pass (see OpenTopoMap/mapnik/osm2pgsql/routes.lua)
# against the same bayarea.osm.pbf and same "gis" database as
# 03_import_osm.sh's classic-backend import. Only adds the route_ways
# table; doesn't touch/replace planet_osm_*.
set -euo pipefail
source /opt/pipeline/scripts/00_env.sh

echo "[03b] importing route relations (flex backend) into database '$PGDATABASE'"
psql -d "$PGDATABASE" -c "DROP TABLE IF EXISTS route_ways;"
osm2pgsql -O flex -S "$MAPNIK_DIR/osm2pgsql/routes.lua" -d "$PGDATABASE" "$WORK_DIR/bayarea.osm.pbf"
