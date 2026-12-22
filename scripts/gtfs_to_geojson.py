#!/usr/bin/env python3
"""Convert a GTFS feed's routes.txt/trips.txt/shapes.txt into one GeoJSON
LineString feature per (route_id, shape_id), filtered to a bbox.

Bus only (route_type=3) by default -- rail/ferry/tram GTFS route_types are
skipped since those modes are already rendered from OSM data in this style.
"""
import argparse
import csv
import json
import os
import sys


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--gtfs-dir", required=True)
    parser.add_argument("--out", required=True)
    parser.add_argument("--route-types", default="3", help="comma-separated GTFS route_type codes to keep")
    parser.add_argument("--west", type=float, default=float(os.environ["BBOX_WEST"]))
    parser.add_argument("--south", type=float, default=float(os.environ["BBOX_SOUTH"]))
    parser.add_argument("--east", type=float, default=float(os.environ["BBOX_EAST"]))
    parser.add_argument("--north", type=float, default=float(os.environ["BBOX_NORTH"]))
    parser.add_argument("--buffer-deg", type=float, default=0.05)
    args = parser.parse_args()

    keep_types = set(args.route_types.split(","))
    west = args.west - args.buffer_deg
    south = args.south - args.buffer_deg
    east = args.east + args.buffer_deg
    north = args.north + args.buffer_deg

    print("loading routes.txt...", file=sys.stderr)
    route_meta = {}
    with open(f"{args.gtfs_dir}/routes.txt", encoding="utf-8-sig") as f:
        for row in csv.DictReader(f):
            if row["route_type"] in keep_types:
                route_meta[row["route_id"]] = {
                    "agency_id": row.get("agency_id", ""),
                    "route_short_name": row.get("route_short_name", ""),
                    "route_long_name": row.get("route_long_name", ""),
                }
    print(f"  {len(route_meta)} routes matching route_type in {keep_types}", file=sys.stderr)

    print("loading trips.txt (route_id -> shape_id)...", file=sys.stderr)
    shape_to_route = {}
    with open(f"{args.gtfs_dir}/trips.txt", encoding="utf-8-sig") as f:
        for row in csv.DictReader(f):
            rid = row["route_id"]
            sid = row.get("shape_id")
            if rid in route_meta and sid and sid not in shape_to_route:
                shape_to_route[sid] = rid
    print(f"  {len(shape_to_route)} distinct shapes", file=sys.stderr)

    print("loading shapes.txt...", file=sys.stderr)
    shape_points = {}
    with open(f"{args.gtfs_dir}/shapes.txt", encoding="utf-8-sig") as f:
        for row in csv.DictReader(f):
            sid = row["shape_id"]
            if sid not in shape_to_route:
                continue
            shape_points.setdefault(sid, []).append((
                int(row["shape_pt_sequence"]),
                float(row["shape_pt_lon"]),
                float(row["shape_pt_lat"]),
            ))
    print(f"  loaded points for {len(shape_points)} shapes", file=sys.stderr)

    features = []
    for sid, pts in shape_points.items():
        pts.sort(key=lambda p: p[0])
        coords = [(lon, lat) for _, lon, lat in pts]
        if not any(west <= lon <= east and south <= lat <= north for lon, lat in coords):
            continue
        rid = shape_to_route[sid]
        meta = route_meta[rid]
        features.append({
            "type": "Feature",
            "geometry": {"type": "LineString", "coordinates": coords},
            "properties": {
                "route_id": rid,
                "shape_id": sid,
                "agency_id": meta["agency_id"],
                "route_short_name": meta["route_short_name"],
                "route_long_name": meta["route_long_name"],
            },
        })

    print(f"writing {len(features)} features intersecting bbox to {args.out}", file=sys.stderr)
    with open(args.out, "w") as f:
        json.dump({"type": "FeatureCollection", "features": features}, f)


if __name__ == "__main__":
    main()
