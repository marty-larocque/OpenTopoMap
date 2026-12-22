#!/bin/bash
set -euo pipefail
source /opt/pipeline/scripts/00_env.sh
cd "$WORK_DIR"

# Skadi tiles from AWS are already void-filled, so we skip gdal_fillnodata
# and go straight to merging + reprojecting into Mercator.
echo "[05] merging DEM tiles"
gdalbuildvrt -q hgt/merged.vrt hgt/*.hgt

# Clip to the render bbox (+3km buffer, so hillshade/contours don't hard-cut
# right at the image edge) instead of warping the whole downloaded-tile
# extent — for a peninsula-sized bbox at 30m that's the difference between
# ~4M and ~65M pixels.
read -r X0 Y0 X1 Y1 <<<"$(python3 - "$BBOX_WEST" "$BBOX_SOUTH" "$BBOX_EAST" "$BBOX_NORTH" <<'PY'
import sys, math
west, south, east, north = map(float, sys.argv[1:5])
def merc(lon, lat):
    x = lon * 20037508.34 / 180
    y = math.log(math.tan((90 + lat) * math.pi / 360)) / (math.pi / 180) * 20037508.34 / 180
    return x, y
x0, y0 = merc(west, south)
x1, y1 = merc(east, north)
buf = 3000
print(x0 - buf, y0 - buf, x1 + buf, y1 + buf)
PY
)"

echo "[05] reprojecting to Mercator @ 30m (native SRTM resolution)"
gdalwarp -q \
    -t_srs "+proj=merc +ellps=sphere +R=6378137 +a=6378137 +units=m" \
    -te "$X0" "$Y0" "$X1" "$Y1" \
    -r bilinear -tr 30 30 \
    -co COMPRESS=LZW -co PREDICTOR=2 \
    hgt/merged.vrt warp.tif -overwrite

echo "[05] generating hillshade"
gdaldem hillshade -z 2 -compute_edges -co COMPRESS=LZW warp.tif hillshade.tif

echo "[05] generating color relief"
gdaldem color-relief -alpha warp.tif "$MAPNIK_DIR/relief_color_text_file.txt" relief.tif

# The style references different filenames per zoom level (a multi-resolution
# pyramid, meant for a tile server). We're rendering one fixed area at one
# scale, so point every filename mapnik might look for at the same DEM output.
for name in hillshade-5000 hillshade-1000 hillshade-500 hillshade-30m-jpeg; do
    ln -sf "$WORK_DIR/hillshade.tif" "$DEM_DIR/${name}.tif"
done
for name in relief-5000 relief-500; do
    ln -sf "$WORK_DIR/relief.tif" "$DEM_DIR/${name}.tif"
done
