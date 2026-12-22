#!/bin/bash
# opentopomap.xml queries a third database, "lowzoom", for continent/world-scale
# generalized geometry (built upstream from a full-planet import via
# mapnik/tools/update_lowzoom.sh — out of scope for a small regional extract,
# and mostly irrelevant at the zoom range we're rendering at anyway). mapnik's
# load_map() opens every layer's datasource eagerly regardless of whether its
# scale rules end up active, so these tables need to exist with the right
# columns/geometry types even though we leave them empty.
#
# Known gap from leaving these empty: bay/lake/strait name labels
# (text-water-lowzoom) and natural-area name labels (text-natural-areas-*)
# are scale-gated into our render's zoom range and will be missing. Populate
# `lowzoom.lakelabels` / `lowzoom.naturalarealabels` yourself (see
# OpenTopoMap/mapnik/tools/) if you want them.
set -euo pipefail
source /opt/pipeline/scripts/00_env.sh

psql -d "$LOWZOOM_DB" <<'SQL'
CREATE TABLE IF NOT EXISTS landuse (
    way geometry(Geometry,3857), landuse text, "natural" text
);
CREATE TABLE IF NOT EXISTS water (
    way geometry(Geometry,3857), "natural" text, water text,
    waterway text, way_area real, name text
);
CREATE TABLE IF NOT EXISTS borders (
    way geometry(LineString,3857), boundary text, admin_level text
);
CREATE TABLE IF NOT EXISTS railways (
    way geometry(LineString,3857), railway text, "service" text, tunnel text
);
CREATE TABLE IF NOT EXISTS roads (
    way geometry(LineString,3857), highway text
);
CREATE TABLE IF NOT EXISTS naturalarealabels (
    way geometry(Point,3857), name text, areatype text,
    way_area real, nextregionsize real, subregionsize real
);
CREATE TABLE IF NOT EXISTS lakelabels (
    way geometry(Point,3857), name text, lake_area real, label text
);
CREATE TABLE IF NOT EXISTS cities (
    way geometry(Point,3857), admin_level text, name text,
    capital text, place text, population bigint
);
SQL
