#!/usr/bin/env python3
"""Render a fixed lon/lat bbox from the OpenTopoMap style to a PNG.

Adapted from OpenTopoMap's mapnik_render_tile.py, but renders one bbox at a
fixed pixel size instead of a single XYZ tile.
"""
import argparse
import glob
import math
import os
import sys

import mapnik

EARTH_RADIUS = 6378137.0  # spherical, matches OpenTopoMap's own merc srs900913


def lonlat_to_merc(lon, lat):
    x = math.radians(lon) * EARTH_RADIUS
    y = math.log(math.tan(math.pi / 4 + math.radians(lat) / 2)) * EARTH_RADIUS
    return x, y


def register_plugins_and_fonts():
    # This build of python3-mapnik has no inputpluginspath/fontscollectionpath
    # module attributes, so locate the plugin dir ourselves (Ubuntu 22.04:
    # /usr/lib/mapnik/3.1/input) and register explicitly.
    for pattern in ("/usr/lib/*/mapnik/*/input", "/usr/lib/mapnik/*/input"):
        for path in glob.glob(pattern):
            mapnik.register_plugins(path)
    mapnik.register_fonts("/usr/share/fonts")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--style", default="/opt/OpenTopoMap/mapnik/opentopomap.xml")
    parser.add_argument("--west", type=float, default=float(os.environ["BBOX_WEST"]))
    parser.add_argument("--south", type=float, default=float(os.environ["BBOX_SOUTH"]))
    parser.add_argument("--east", type=float, default=float(os.environ["BBOX_EAST"]))
    parser.add_argument("--north", type=float, default=float(os.environ["BBOX_NORTH"]))
    # 11000x13320 matches this bbox's aspect ratio (~0.75:1) at ~300 DPI for a
    # 36x44in print, and lands scale_denominator around 18,000 (zoom15
    # bucket) — individual hiking trails render with SAC-scale dash styling.
    # Below ~3500px width, several layers (roads, some landuse) fall back to
    # the empty `lowzoom` stub tables (see setup_lowzoom_stub.sh) and vanish.
    parser.add_argument("--width", type=int, default=11000)
    parser.add_argument("--height", type=int, default=13320)
    parser.add_argument("--out", default="/opt/output/peninsula.png")
    args = parser.parse_args()

    register_plugins_and_fonts()

    m = mapnik.Map(args.width, args.height)
    mapnik.load_map(m, args.style)

    # This mapnik build lacks -DMAPNIK_USE_PROJ4, so mapnik.ProjTransform is
    # unavailable entirely (fails even between two fully-spelled-out proj4
    # strings, not just EPSG lookups) — do the lon/lat -> spherical Mercator
    # conversion ourselves instead of going through mapnik/proj4 at all.
    x0, y0 = lonlat_to_merc(args.west, args.south)
    x1, y1 = lonlat_to_merc(args.east, args.north)
    bbox = mapnik.Box2d(x0, y0, x1, y1)

    m.zoom_to_box(bbox)
    print(f"envelope={m.envelope()} scale_denominator={m.scale_denominator()}", file=sys.stderr)

    os.makedirs(os.path.dirname(args.out), exist_ok=True)
    mapnik.render_to_file(m, args.out)
    print(f"wrote {args.out}")


if __name__ == "__main__":
    main()
