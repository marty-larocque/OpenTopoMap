#!/bin/bash
set -euo pipefail
source /opt/pipeline/scripts/00_env.sh

# --- start postgres (data dir lives on a named docker volume, see run.sh) ---
# Debian/Ubuntu's postgresql package keeps config under /etc/postgresql/14/main
# (not inside PGDATA) and manages clusters via pg_ctlcluster; the "main"
# cluster itself was already created (initdb'd) by apt during image build,
# so a fresh named volume mounted over /var/lib/postgresql (auto-populated by
# docker from the image) already has a valid, empty cluster ready to start.
mkdir -p /var/run/postgresql && chown postgres:postgres /var/run/postgresql
gosu postgres pg_ctlcluster 14 main start

if ! gosu postgres psql -tAc "SELECT 1 FROM pg_roles WHERE rolname='root'" | grep -q 1; then
    gosu postgres createuser -s root
fi

createdb_if_missing() {
    local db="$1"
    if ! gosu postgres psql -lqt | cut -d '|' -f 1 | grep -qw "$db"; then
        echo "[entrypoint] creating database $db"
        gosu postgres createdb "$db"
        gosu postgres psql -d "$db" -c 'CREATE EXTENSION postgis;'
    fi
}
createdb_if_missing "$PGDATABASE"
createdb_if_missing "$CONTOURS_DB"
createdb_if_missing "$LOWZOOM_DB"

# scripts below run as root, which we just made a postgres superuser role so
# that peer auth on the unix socket (OS user == role name) works without a password.
export PGHOST=/var/run/postgresql

bash /opt/pipeline/scripts/setup_lowzoom_stub.sh
bash /opt/pipeline/scripts/setup_gis_stub_functions.sh

STAGES=(01_fetch_static_data 02_fetch_osm_extract 03_import_osm 03b_import_routes 03c_import_bike_parking 04_fetch_dem 05_process_dem 06_generate_contours)
for stage in "${STAGES[@]}"; do
    marker="$WORK_DIR/.done_${stage}"
    if [ -f "$marker" ]; then
        echo "[entrypoint] skipping $stage (already done, rm $marker to redo)"
        continue
    fi
    echo "[entrypoint] running $stage"
    bash "/opt/pipeline/scripts/${stage}.sh"
    touch "$marker"
done

# Another upstream preprocessing artifact (mapnik/tools/update_isolations.sh
# computes topographic isolation per peak into this column) that the style
# expects to exist on planet_osm_point. Stub as NULL — same "known gap"
# pattern as setup_gis_stub_functions.sh (peak symbols just won't be sized/
# ordered by isolation).
psql -d "$PGDATABASE" -c \
    'ALTER TABLE planet_osm_point ADD COLUMN IF NOT EXISTS otm_isolation integer;'
psql -d "$PGDATABASE" -c \
    'ALTER TABLE planet_osm_polygon ADD COLUMN IF NOT EXISTS otm_isolation integer;'

# CUSTOMIZATION: public_land_polygons view, used by opentopomap.xml's
# "areas"/"public-lands-border"/"public-lands-text" Layers. Recovers
# public/protected land that osm2pgsql's classic backend routed into
# planet_osm_line instead of planet_osm_polygon: a closed way tagged only
# boundary=protected_area/national_park (no landuse/leisure tag riding
# along) isn't polygon-eligible per osm2pgsql/opentopomap.style, which
# flags "boundary" as "linear" (correct for boundary=administrative,
# which really is a shared line between adjacent areas -- wrong for a
# lone closed way that's just using "boundary" to mean "this is a single
# protected area's edge"). Found via Burleigh H. Murray Ranch State Park,
# which was missing from the map entirely; turned out to be 1 of ~106 such
# ways in the whole California extract. Recovering them here (view, not a
# osm2pgsql/routes.lua-style import-time table) keeps this independent of
# the classic-backend import step, computed fresh every run, and
# reusable across all three Layers instead of tripling the same UNION
# inline in each one's SQL.
#
# Also drops the *smaller* of two polygons when they're really the same
# land mapped twice -- found chasing a user report of a missing label on
# "Golden Gate National Recreation Area": it turned out that specific
# GGNRA polygon isn't just adjacent to "Rancho Corral de Tierra", it's
# essentially the *same land* (91.7% of GGNRA's area here is covered by
# Rancho Corral de Tierra, 99.9997% of Rancho Corral de Tierra is covered
# by GGNRA) -- two OSM entities for one place, a broad administrative
# GGNRA unit and a specific named sub-parcel within it (GGNRA is known for
# being mapped as many disjoint/overlapping sub-units rather than one
# simple boundary). That's not just a label collision: without this
# exclusion, "areas"/"public-lands-border" also draw the same fill/border
# twice (both federal/NPS, same color, so it's invisible as a *duplicate*
# but doubles the effective opacity/stroke). Rule: drop a polygon if
# another, LARGER, differently-named public-land polygon covers more than
# half of it -- keep the bigger unit (originally kept the smaller, more
# specific one instead; changed on request -- the smaller one is rarely
# a perfect subset, so dropping the bigger one could silently erase the
# sliver of area the smaller one doesn't cover; keeping the bigger one
# risks losing the more specific name, but never drops coverage). See
# ../CUSTOMIZATIONS.md
psql -d "$PGDATABASE" <<'SQL'
CREATE OR REPLACE VIEW public_land_polygons AS
SELECT way, landuse, leisure, boundary, name, operator, way_area,
    CASE WHEN operator ILIKE '%national park service%' OR operator ILIKE '%fish and wildlife service%' OR operator ILIKE '%bureau of land management%' OR operator ILIKE '%forest service%' THEN 'federal'
         WHEN operator ILIKE '%midpeninsula regional open space%' OR operator ILIKE '%department of parks and recreation%' OR operator ILIKE '%regional park district%' OR operator ILIKE '%department of fish and%' THEN 'regional'
         ELSE 'local' END AS land_class
FROM (
    SELECT way, landuse, leisure, boundary, name, operator, way_area
    FROM planet_osm_polygon
    WHERE (landuse IS NOT NULL) OR (leisure IS NOT NULL) OR (boundary IN ('protected_area', 'national_park'))
    UNION ALL
    SELECT ST_MakePolygon(way) AS way, NULL::text AS landuse, NULL::text AS leisure, boundary, name, operator,
           ST_Area(ST_MakePolygon(way)) AS way_area
    FROM planet_osm_line
    WHERE osm_id > 0
      AND boundary IN ('protected_area', 'national_park')
      AND ST_IsClosed(way)
      AND ST_NPoints(way) > 3
) combined
WHERE NOT EXISTS (
    SELECT 1 FROM planet_osm_polygon larger
    WHERE (larger.leisure IS NOT NULL OR larger.boundary IN ('protected_area', 'national_park'))
      AND larger.way_area > combined.way_area
      AND larger.name IS DISTINCT FROM combined.name
      AND ST_Intersects(larger.way, combined.way)
      AND ST_Area(ST_Intersection(larger.way, combined.way)) > 0.5 * combined.way_area
);
SQL

# Not run through the generic STAGES loop above: it needs to actually import
# (and create its own success marker) once GTFS_511_TOKEN is provided, even
# on a run where earlier stages were already marked done. Cheap no-op if
# already imported or if the token still isn't set.
if [ ! -f "$WORK_DIR/.done_08_import_gtfs" ]; then
    bash /opt/pipeline/scripts/08_import_gtfs.sh
    if [ -n "${GTFS_511_TOKEN:-}" ]; then
        touch "$WORK_DIR/.done_08_import_gtfs"
    fi
fi

# CUSTOMIZATION: secure bike parking from the operators' own sites. Outside
# the STAGES loop for the same reason as 08 above, plus one of its own: this
# one is a *scrape* of two undocumented sources, so it is worth re-running
# periodically to pick up new facilities rather than being frozen behind a
# marker after the first success. Cheap (two HTTP GETs) and self-skipping on
# failure, so it just runs every time.
# Dropped first because 08b imports with "ogr2ogr -overwrite", which DROPs
# secure_bike_parking_ext -- a view depending on it would block that drop.
psql -d "$PGDATABASE" -c 'DROP VIEW IF EXISTS secure_bike_parking;'
bash /opt/pipeline/scripts/08b_import_secure_bike_parking.sh

# Stubs so the view (and mapnik's eager datasource open at load_map time)
# work on a first run where the scrape failed, or before 03c has ever run.
psql -d "$PGDATABASE" <<'SQL'
CREATE TABLE IF NOT EXISTS secure_bike_parking_ext (
    way geometry(Point,3857), facility_class text, name text, city text, capacity integer, source text);
CREATE TABLE IF NOT EXISTS osm_secure_bike_parking_points (
    geom geometry(Point,3857), bicycle_parking text, operator text, brand text,
    name text, access text, fee text, capacity text);
CREATE TABLE IF NOT EXISTS osm_secure_bike_parking_areas (
    geom geometry(Geometry,3857), bicycle_parking text, operator text, brand text,
    name text, access text, fee text, capacity text);
SQL

# CUSTOMIZATION: secure_bike_parking view, used by opentopomap.xml's
# "bike-parking" Layer. Unions the scraped operator data (which carries the
# branded classes) with OSM's generic secure parking (gray), then collapses
# near-duplicates.
#
# The dedup is the substance here. The same physical facility routinely
# appears in more than one source: Bike Hub's map lists BikeLink locker banks
# it manages ("BART BikeLink - Embarcadero") which are also in BikeLink's own
# list, and OSM separately has many of these as bicycle_parking=lockers. Drawn
# raw that is two or three icons stacked on one spot, and since
# PointSymbolizer defaults to allow-overlap="false" the *arbitrary* one wins.
# So cluster within ~40 m and keep the highest-priority class:
# valet > bikehub > bikelink > other_secure. Priority is by specificity --
# a staffed valet facility that OSM also knows as a plain locker bank should
# read as valet, not gray.
#
# eps is in SRID 3857 units, which at this latitude are inflated by about
# 1/cos(37.7) = 1.26x relative to real metres, so 50 units is roughly 40 m on
# the ground. minpoints := 1 so an isolated facility forms its own cluster
# rather than being discarded as noise.
psql -d "$PGDATABASE" <<'SQL'
CREATE OR REPLACE VIEW secure_bike_parking AS
WITH all_pts AS (
    SELECT way, facility_class, name FROM secure_bike_parking_ext
    UNION ALL
    SELECT geom, 'other_secure', name FROM osm_secure_bike_parking_points
    UNION ALL
    SELECT ST_PointOnSurface(geom), 'other_secure', name FROM osm_secure_bike_parking_areas
), ranked AS (
    SELECT way, facility_class, name,
           CASE facility_class
               WHEN 'bikehub_valet' THEN 1
               WHEN 'bikehub'       THEN 2
               WHEN 'bikelink'      THEN 3
               ELSE 4
           END AS pri,
           ST_ClusterDBSCAN(way, eps := 50, minpoints := 1) OVER () AS cid
    FROM all_pts
    WHERE way IS NOT NULL
)
SELECT DISTINCT ON (cid) way, facility_class, name
FROM ranked
ORDER BY cid, pri;
SQL

# CUSTOMIZATION: renders every map in $MAPS (see 00_env.sh) instead of a
# single hard-coded peninsula render. With any arguments, falls back to the
# old single-render behaviour so the documented override still works:
#   ./run.sh --width 16000 --height 19350 --out /opt/output/peninsula_huge.png
# In that mode the bbox defaults to MAP_peninsula and you are responsible for
# passing a --width/--height matching its aspect ratio.
render_one() {
    local name="$1" west="$2" south="$3" east="$4" north="$5" width="$6" height="$7" corner="$8"
    local out="/opt/output/${name}.png"

    echo "[entrypoint] rendering $name (${width}x${height})"
    python3 /opt/pipeline/scripts/07_render.py \
        --west "$west" --south "$south" --east "$east" --north "$north" \
        --width "$width" --height "$height" --out "$out"

    echo "[entrypoint] adding legend + scale bar to $name"
    python3 /opt/pipeline/scripts/09_add_legend.py --image "$out" \
        --corner "$corner" \
        --bbox-west "$west" --bbox-south "$south" \
        --bbox-east "$east" --bbox-north "$north"
}

if [ "$#" -gt 0 ]; then
    echo "[entrypoint] rendering (single-render override mode: $*)"
    python3 /opt/pipeline/scripts/07_render.py "$@"

    OUT_PATH="/opt/output/peninsula.png"
    prev=""
    for i in "$@"; do
        case "$prev" in --out) OUT_PATH="$i" ;; esac
        prev="$i"
    done
    read -r _w _s _e _n _ _ _corner <<<"$MAP_peninsula"
    echo "[entrypoint] adding legend + scale bar"
    python3 /opt/pipeline/scripts/09_add_legend.py --image "$OUT_PATH" \
        --corner "$_corner" \
        --bbox-west "$_w" --bbox-south "$_s" --bbox-east "$_e" --bbox-north "$_n"
else
    for map_name in $MAPS; do
        spec_var="MAP_${map_name}"
        read -r m_w m_s m_e m_n m_width m_height m_corner <<<"${!spec_var}"
        render_one "$map_name" "$m_w" "$m_s" "$m_e" "$m_n" "$m_width" "$m_height" "$m_corner"
    done
fi
