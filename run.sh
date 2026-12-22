#!/bin/bash
# Build (if needed) and run the render pipeline. Postgres data and downloaded
# OSM/DEM data persist in named docker volumes and a host ./data dir across
# runs, so re-running after a style tweak only re-does the render step.
#
# Usage:
#   ./run.sh                       # build image (if needed) + render with defaults
#   ./run.sh --width 16000 --height 19350 --out /opt/output/peninsula_huge.png
#   REBUILD=1 ./run.sh              # force image rebuild (after Dockerfile/script changes)
set -euo pipefail
cd "$(dirname "$0")"

IMAGE=otm-bayarea

# The "default" docker context on this machine doesn't reach a running daemon;
# colima (already installed/running via homebrew) does. Override with
# DOCKER_CTX=default if your setup differs.
CTX="${DOCKER_CTX:-colima}"
DOCKER=(docker --context "$CTX")

if [ "${REBUILD:-0}" = "1" ] || ! "${DOCKER[@]}" image inspect "$IMAGE" >/dev/null 2>&1; then
    "${DOCKER[@]}" build -t "$IMAGE" .
fi

mkdir -p data/dem output

# GTFS_511_TOKEN (free token from https://511.org/open-data/token, for the
# bus-routes layer) is passed through if set in your shell -- never stored
# in a file in this repo. Without it, that one layer is silently skipped.
GTFS_ARGS=()
if [ -n "${GTFS_511_TOKEN:-}" ]; then
    GTFS_ARGS=(-e "GTFS_511_TOKEN=${GTFS_511_TOKEN}")
fi

"${DOCKER[@]}" run --rm \
    -v otm-pgdata:/var/lib/postgresql \
    -v otm-work:/opt/work \
    -v "$(pwd):/opt/OpenTopoMap" \
    -v "$(pwd)/data:/opt/OpenTopoMap/mapnik/data" \
    -v "$(pwd)/data/dem:/opt/OpenTopoMap/mapnik/dem" \
    -v "$(pwd)/output:/opt/output" \
    ${GTFS_ARGS[@]+"${GTFS_ARGS[@]}"} \
    "$IMAGE" "$@"
