# Shared configuration for the render pipeline.
# Edit MAPS / MAP_<name> to change what gets rendered; BBOX_* below is the
# data-preparation extent and must stay the union of them.

# Maps rendered by this pipeline. Each MAP_<name> is
# "west south east north width_px height_px legend_corner".
#
# legend_corner matters more than it sounds: the legend panel is ~625x977px
# and is drawn opaque over the map. bottom-left is fine on peninsula (open
# water off Pacifica) but lands squarely on San Francisco's southwest --
# Lake Merced and Fort Funston -- on sfbay, whose whole point is SF. sfbay
# therefore puts it bottom-right, over the Hayward/Castro Valley hills, the
# least load-bearing corner of that frame.
#
# Both maps are the same pixel count and the SAME GROUND SCALE (~5.06 m/px,
# scale_denominator ~18,080 -- the zoom15 bucket, where roads/landuse come
# from real `gis` data rather than the empty lowzoom stubs; see README).
# peninsula is portrait, sfbay is landscape: 11000x13320 vs 13320x11000.
#
# sfbay's bounds are not round numbers on purpose -- south was chosen to hold
# all of San Francisco (its southern border is 37.7045, just inside 37.700),
# then north was *solved* so the mercator extent divided by the pixel extent
# equals peninsula's 5.05998 m/px exactly in both axes. Changing the north or
# south edge means re-solving the other, or the two maps stop sharing a scale.
#
# The window was then shifted 0.121091 deg west (20% of its width), to trade
# East Bay coverage for Marin per an explicit ask.
# A pure longitude shift preserves the mercator width exactly, so it costs
# the shared scale nothing -- only east/west coverage moves.
# Covers: all of SF; Marin through Sausalito, Mill Valley, Tiburon,
# San Rafael, Mt Tamalpais and Stinson Beach; the East Bay through Richmond,
# Berkeley, Oakland, Alameda, Orinda and San Leandro. Walnut Creek and
# Concord fell outside with that shift; Bolinas and Novato are still out.
export MAPS="peninsula sfbay"
# SF Peninsula: Golden Gate down to south of Mountain View, coast to bay shore.
export MAP_peninsula="-122.55 37.35 -122.05 37.83 11000 13320 bottom-left"
# SF + Marin + East Bay, landscape.
export MAP_sfbay="-122.681091 37.70 -122.075636 38.094555 13320 11000 bottom-right"

# BBOX_* is the UNION of every map above -- it is the data-preparation extent
# (water polygon crop, OSM extract, DEM tiles, hillshade/relief clip, contour
# generation, GTFS filtering), NOT what gets rendered. Each map renders its
# own MAP_<name> bbox. Keep this as the bounding box of all of them or the
# second map renders with no hillshade/contours outside the first map's area.
export BBOX_WEST=-122.681091
export BBOX_SOUTH=37.35
export BBOX_EAST=-122.05
export BBOX_NORTH=38.094555

export OTM_DIR=/opt/OpenTopoMap
export MAPNIK_DIR="$OTM_DIR/mapnik"
export DATA_DIR="$MAPNIK_DIR/data"
export DEM_DIR="$MAPNIK_DIR/dem"
export WORK_DIR=/opt/work

export PGDATABASE=gis
export CONTOURS_DB=contours
export LOWZOOM_DB=lowzoom

mkdir -p "$DATA_DIR" "$DEM_DIR" "$WORK_DIR"
