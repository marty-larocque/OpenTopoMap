#!/usr/bin/env python3
"""Fetch secure bike-parking facilities from the two operators' own sites.

Why this exists: OSM's coverage of these is poor. Measured against BikeLink's
own list inside this project's render bbox, OSM had 37 of 111 BikeLink
facilities tagged as BikeLink (another 33 exist in OSM as plain
amenity=bicycle_parking with nothing naming the operator, and 41 are absent
entirely), and exactly 1 of 12 Bike Hub facilities. So the brand layer is
sourced from the operators directly rather than from OSM; OSM is still used,
separately, for the generic "other secure parking" class (see
OpenTopoMap/mapnik/osm2pgsql/bike_parking.lua).

Both sources are scraped, NOT documented APIs. Neither operator publishes one.
Expect both of these to break without warning; that is what --min-features is
for. Neither site states a data license, so this is fine for a personal
render but do not redistribute the output.

  BikeLink  https://www.bikelink.org/maps/list
            The whole dataset is embedded in the page as HTML-escaped JSON in
            a single data-maps--list-locations-value attribute, so one plain
            GET and one attribute parse gets every facility with coordinates.
            No JS execution, no pagination. 745 facilities nationwide at time
            of writing, all with latitude/longitude.

  Bike Hub  https://www.bikehub.com/articles/bike-parking-map-pg1207.htm
            The page is just a Google My Maps iframe; My Maps exposes the
            underlying placemarks as KML at
            /maps/d/kml?mid=<mid>&forcekml=1. The mid is read out of the
            iframe src rather than hard-coded, so re-pointing their map at a
            new My Maps document doesn't silently yield an empty layer.

Output is one GeoJSON FeatureCollection with a `facility_class` property:
bikelink | bikehub | bikehub_valet | other_secure.
"""
import argparse
import html
import json
import re
import sys
import urllib.request
import xml.etree.ElementTree as ET

BIKELINK_LIST = "https://www.bikelink.org/maps/list"
BIKEHUB_MAP = "https://www.bikehub.com/articles/bike-parking-map-pg1207.htm"
KML_TEMPLATE = "https://www.google.com/maps/d/kml?mid={mid}&forcekml=1"

KML_NS = {"k": "http://www.opengis.net/kml/2.2"}

# Bike Hub placemarks carry no type field -- the name prefix is the only
# signal, and it distinguishes what they *operate* from what they *manage*:
# "BART BikeLink - Ashby" is a BikeLink locker bank, "BART Bikeep - Concord"
# is a Bikeep smart rack. Only the rest are Bike Hub's own facilities.
BIKEHUB_NAME_IS_BIKELINK = re.compile(r"\bbikelink\b", re.I)
BIKEHUB_NAME_IS_BIKEEP = re.compile(r"\bbikeep\b", re.I)

# Which Bike Hub facilities are actually staffed valet, read off their own
# program pages (bikehub.com/bart/ and bikehub.com/caltrain/) rather than
# guessed from the name -- "Bike Station" in the name does NOT imply valet.
# Per those pages: Downtown Berkeley, Fruitvale and Uptown list "Free Valet
# Parking (during staffed hours)" in Services; Caltrain Downtown SF (311
# Townsend) is "Staffed: 7am-7pm Weekdays / Free Valet Bike Parking". By
# contrast MacArthur and Pleasant Hill list only BikeLink/Bikeep (Pleasant
# Hill's staffed operation is marked closed), and Caltrain Palo Alto, Menlo
# Park and Redwood City are explicitly "Controlled-access self parking 24/7".
# Hand-maintained because it comes from prose on those pages, which no
# machine-readable source mirrors -- re-check it when refreshing this data.
BIKEHUB_VALET_NAMES = {
    "bart bike station - berkeley",
    "bart bike station - fruitvale",
    "bart bike repairs - uptown",
    "caltrain sf bike station",
}

# Bike Hub's map includes one pure repair shop with no parking. It is kept
# (as valet) only because their BART page lists valet parking at Uptown too;
# anything that is *only* repairs would be dropped here instead.


def fetch(url, timeout=60):
    req = urllib.request.Request(url, headers={"Accept": "*/*"})
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return r.read().decode("utf-8", errors="replace")


def norm_name(s):
    """Collapse whitespace in a facility name.

    Bike Hub's KML names use a non-breaking space in several places ("BART\\xa0Bike
    Station - Berkeley") and at least one has an embedded newline, so neither
    exact comparison nor a plain .strip() is enough to match them reliably.
    """
    return re.sub(r"\s+", " ", (s or "").replace(" ", " ")).strip()


def fetch_bikelink():
    """Return [(lon, lat, props)] for every BikeLink facility."""
    page = fetch(BIKELINK_LIST)
    m = re.search(r'data-maps--list-locations-value="(.*?)"', page, re.S)
    if not m:
        raise SystemExit(
            "08b: BikeLink page no longer contains "
            "data-maps--list-locations-value -- their page structure changed; "
            "re-inspect %s" % BIKELINK_LIST
        )
    try:
        rows = json.loads(html.unescape(m.group(1)))
    except json.JSONDecodeError as e:
        raise SystemExit("08b: BikeLink embedded JSON did not parse: %s" % e)

    out = []
    for d in rows:
        lon, lat = d.get("longitude"), d.get("latitude")
        if lon is None or lat is None:
            continue
        if d.get("coming_soon"):
            continue
        out.append(
            (
                float(lon),
                float(lat),
                {
                    "facility_class": "bikelink",
                    "name": norm_name(d.get("human_name")),
                    "city": (d.get("city") or "").strip(),
                    "capacity": d.get("num_spaces") or 0,
                    "source": "bikelink.org",
                },
            )
        )
    return out


def fetch_bikehub():
    """Return [(lon, lat, props)] for every Bike Hub map placemark."""
    page = fetch(BIKEHUB_MAP)
    m = re.search(r"google\.com/maps/d/embed\?mid=([A-Za-z0-9_-]+)", page)
    if not m:
        raise SystemExit(
            "08b: no Google My Maps iframe found on the Bike Hub page -- they "
            "changed how the map is embedded; re-inspect %s" % BIKEHUB_MAP
        )
    kml = fetch(KML_TEMPLATE.format(mid=m.group(1)))
    try:
        root = ET.fromstring(kml)
    except ET.ParseError as e:
        raise SystemExit("08b: Bike Hub KML did not parse: %s" % e)

    out = []
    for pm in root.findall(".//k:Placemark", KML_NS):
        name_el = pm.find("k:name", KML_NS)
        coord_el = pm.find(".//k:coordinates", KML_NS)
        if name_el is None or coord_el is None or not coord_el.text:
            continue
        name = norm_name(name_el.text)
        parts = coord_el.text.strip().split(",")
        if len(parts) < 2:
            continue
        lon, lat = float(parts[0]), float(parts[1])

        if BIKEHUB_NAME_IS_BIKELINK.search(name):
            cls = "bikelink"
        elif BIKEHUB_NAME_IS_BIKEEP.search(name):
            cls = "other_secure"
        elif name.lower() in BIKEHUB_VALET_NAMES:
            cls = "bikehub_valet"
        else:
            cls = "bikehub"

        out.append(
            (
                lon,
                lat,
                {
                    "facility_class": cls,
                    "name": name,
                    "city": "",
                    "capacity": 0,
                    "source": "bikehub.com",
                },
            )
        )
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", required=True)
    ap.add_argument(
        "--min-features",
        type=int,
        default=200,
        help="fail rather than write a near-empty layer if a scrape silently "
        "starts returning nothing (both sources are undocumented and can "
        "change shape at any time)",
    )
    args = ap.parse_args()

    feats = []
    counts = {}
    for label, fn in (("bikelink", fetch_bikelink), ("bikehub", fetch_bikehub)):
        rows = fn()
        counts[label] = len(rows)
        print("[08b] %s: %d facilities" % (label, len(rows)), file=sys.stderr)
        for lon, lat, props in rows:
            feats.append(
                {
                    "type": "Feature",
                    "geometry": {"type": "Point", "coordinates": [lon, lat]},
                    "properties": props,
                }
            )

    if len(feats) < args.min_features:
        raise SystemExit(
            "08b: only %d features total (%s), expected at least %d -- "
            "treating as a broken scrape rather than importing a gutted "
            "layer. Re-inspect the two sources." % (len(feats), counts, args.min_features)
        )

    by_class = {}
    for f in feats:
        c = f["properties"]["facility_class"]
        by_class[c] = by_class.get(c, 0) + 1
    print("[08b] by class: %s" % by_class, file=sys.stderr)

    with open(args.out, "w") as fh:
        json.dump({"type": "FeatureCollection", "features": feats}, fh)
    print("[08b] wrote %s (%d features)" % (args.out, len(feats)), file=sys.stderr)


if __name__ == "__main__":
    main()
