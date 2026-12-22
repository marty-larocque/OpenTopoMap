#!/bin/bash
# Flex-backend osm2pgsql pass (see OpenTopoMap/mapnik/osm2pgsql/bike_parking.lua)
# against the same bayarea.osm.pbf and same "gis" database as
# 03_import_osm.sh's classic-backend import. Only adds the
# osm_secure_bike_parking_{points,areas} tables; doesn't touch/replace
# planet_osm_* or route_ways.
#
# Needed because the gray "other secure parking" class keys off
# bicycle_parking=lockers/shed/building, and neither that column nor an
# hstore tags column exists in the classic import.
set -euo pipefail
source /opt/pipeline/scripts/00_env.sh

echo "[03c] importing secure bike parking (flex backend) into database '$PGDATABASE'"
psql -d "$PGDATABASE" -c "DROP TABLE IF EXISTS osm_secure_bike_parking_points;"
psql -d "$PGDATABASE" -c "DROP TABLE IF EXISTS osm_secure_bike_parking_areas;"
osm2pgsql -O flex -S "$MAPNIK_DIR/osm2pgsql/bike_parking.lua" -d "$PGDATABASE" "$WORK_DIR/bayarea.osm.pbf"
