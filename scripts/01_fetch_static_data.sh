#!/bin/bash
set -euo pipefail
source /opt/pipeline/scripts/00_env.sh
cd "$DATA_DIR"

fetch_and_unzip() {
    local name="$1" url="$2"
    if [ -d "$name" ]; then
        echo "[01] $name already present, skipping"
        return
    fi
    echo "[01] fetching $name"
    curl -fL -o "${name}.zip" "$url"
    unzip -q "${name}.zip"
    rm "${name}.zip"
}

fetch_and_unzip "water-polygons-split-3857" \
    "https://osmdata.openstreetmap.de/download/water-polygons-split-3857.zip"
fetch_and_unzip "simplified-water-polygons-split-3857" \
    "https://osmdata.openstreetmap.de/download/simplified-water-polygons-split-3857.zip"

# These are global shapefiles (~1GB each). We only need our bbox, so crop them
# in place once, in Web Mercator (EPSG:3857), to keep disk use and query time down.
read -r X0 Y0 X1 Y1 <<<"$(python3 - "$BBOX_WEST" "$BBOX_SOUTH" "$BBOX_EAST" "$BBOX_NORTH" <<'PY'
import sys, math
west, south, east, north = map(float, sys.argv[1:5])
def merc(lon, lat):
    x = lon * 20037508.34 / 180
    y = math.log(math.tan((90 + lat) * math.pi / 360)) / (math.pi / 180) * 20037508.34 / 180
    return x, y
x0, y0 = merc(west, south)
x1, y1 = merc(east, north)
print(x0, y0, x1, y1)
PY
)"

crop_shapefile() {
    local dir="$1" layer="$2"
    local marker="$dir/.cropped"
    if [ -f "$marker" ]; then
        return
    fi
    echo "[01] cropping $layer to bbox"
    ogr2ogr -spat "$X0" "$Y0" "$X1" "$Y1" -f "ESRI Shapefile" "${dir}/cropped" "${dir}/${layer}.shp"
    rm -f "${dir}/${layer}".*
    mv "${dir}/cropped/${layer}".* "$dir/"
    rmdir "${dir}/cropped"
    touch "$marker"
}

crop_shapefile "$DATA_DIR/water-polygons-split-3857" "water_polygons"
crop_shapefile "$DATA_DIR/simplified-water-polygons-split-3857" "simplified_water_polygons"
