#!/bin/bash
# opentopomap.xml calls a couple of custom SQL functions that upstream
# installs via mapnik/tools/*.sql preprocessing scripts (pitchicon.sql,
# viewpointdirection.sql) — out of scope here, same reasoning as
# setup_lowzoom_stub.sh. mapnik's eager per-layer "LIMIT 0" query at
# load_map() time needs these to exist with the right signature/return
# type even though we don't populate real results.
#
# Known gap: sport-pitch icons (soccer/tennis/etc. markings on pitch
# polygons) and viewpoint direction arrows render blank. Install the real
# OpenTopoMap/mapnik/tools/pitchicon.sql / viewpointdirection.sql yourself
# against the gis db if you want them.
set -euo pipefail
source /opt/pipeline/scripts/00_env.sh

psql -d "$PGDATABASE" <<'SQL'
DO $$ BEGIN
    CREATE TYPE pitchicon_result AS (icon text, angle numeric, pitch_area numeric, labelsizefactor numeric);
EXCEPTION WHEN duplicate_object THEN NULL; END $$;

CREATE OR REPLACE FUNCTION getpitchicon(geometry, text) RETURNS pitchicon_result AS
$$ SELECT NULL::text, NULL::numeric, NULL::numeric, NULL::numeric $$
LANGUAGE sql IMMUTABLE;

DO $$ BEGIN
    CREATE TYPE viewpointdirection_result AS (s1 int, a1 numeric, s2 int, a2 numeric);
EXCEPTION WHEN duplicate_object THEN NULL; END $$;

CREATE OR REPLACE FUNCTION viewpointdirection(text) RETURNS viewpointdirection_result AS
$$ SELECT NULL::int, NULL::numeric, NULL::int, NULL::numeric $$
LANGUAGE sql IMMUTABLE;
SQL
