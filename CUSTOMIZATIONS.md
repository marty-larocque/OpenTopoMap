# Customizations vs. upstream (der-stefan/OpenTopoMap)

Living changelog for this fork. Each entry: what changed, in which file(s),
and why — the git log has the diffs, this has the *reasoning*, which the
diffs alone won't tell future-you. Newest first. Each change is also marked
inline in the file it touches with a `<!-- CUSTOMIZATION: ... -->` comment
pointing back here.

Branch: `custom-style` (off `master`, which tracks upstream).

## 2026-10-30 (6) — sfbay panned west, bike parking icons boxed

- **`MAP_sfbay` shifted 0.121091 deg (20% of its width) west**, to
  -122.681091 .. -122.075636, trading East Bay for Marin per an explicit
  ask. Gained: Mt Tamalpais, Stinson Beach, more of the Marin coast. Lost:
  Walnut Creek and Concord. Still in: all of SF (unchanged - the shift does
  not approach either SF edge), Sausalito, Mill Valley, Tiburon, San Rafael,
  Richmond, Berkeley, Oakland, Alameda, Orinda, San Leandro. Still out:
  Bolinas, Novato.
  - **A pure longitude shift is free with respect to the shared scale**:
    east-west extent in mercator depends only on the longitude *difference*,
    which is unchanged, so m/px is identical and the two maps still share a
    scale. This is worth knowing because panning north/south is NOT free the
    same way - mercator y is nonlinear in latitude, so moving a north or
    south edge changes the vertical extent and needs the opposite edge
    re-solved.
  - `BBOX_*` (the data-prep union) widened west to -122.681091 and its east
    edge fell back to peninsula's -122.05. Hillshade/relief (05) and
    contours (06) regenerated; the OSM extract (-122.85) and the SRTM W123
    tiles already covered the new west edge, and the surviving water polygon
    reaches -123.75, so steps 1, 2 and 4 were untouched.
- **Secure bike parking icons are now boxed**: a square outlined in the
  class color with the same glyph, same color, inside it, on a white fill.
  - **Why white fill and not `none`**, which is the one judgement call here:
    over hillshade and dense urban fill an unfilled outline leaves the
    colored glyph nearly unreadable, and a filled "P" box is the
    conventional cartographic treatment regardless.
  - Layout keeps the 14x14 canvas so the style's scale factor stays
    comparable to the unboxed version: a 12.8px box inset 0.6px (so the
    1.2px stroke is not clipped at the canvas edge), glyph scaled 0.72 and
    centered, leaving ~1px of gap.
  - **Size: 30% smaller than the previous symbol**, per the ask -
    14 * 1.9 * 0.7 = 18.6px, hence `transform="scale(1.33)"`. Verified at
    render time: 19x19px of ink, bbox centre exactly on the feature point.
    Net effect is a *smaller* mark than the 27px unboxed glyph, but the box
    outline gives it a hard edge against the map that the bare glyph lacked,
    and it overlaps neighbours less (~75m of ground footprint against
    ~108m).

## 2026-10-30 (5) — Secure bike parking icons made actually visible

Follow-up to (3) below, from user report: "I don't see any on the maps."
They were right, and the first two explanations were both wrong.

- **They were drawing all along.** Established by diffing two renders of the
  same window with and without the `bike-parking` layer: 628 pixels
  differed. Magnifying the real render 3x showed the amber and gray glyphs
  sitting exactly where they should, at Palo Alto Caltrain. The problem was
  purely **size**: 14px at 300 DPI is 1.2mm, which is simply not findable on
  a 36x44in sheet.
- Two wrong diagnoses worth recording so they are not re-tried:
  - *Not a missing/unresolvable symbol path.* Mapnik raises at `load_map`
    time on a missing symbol file (confirmed by accidentally triggering it
    with a bad path in a scratch test), so a clean load already proved the
    SVGs were found.
  - *Not collision, initially.* A/B rendering with `allow-overlap` flipped
    produced identical output at 14px. Counting exact icon-color pixels was
    also a dead end: antialiasing over textured hillshade leaves almost no
    pixels at the pure fill value, and `#2f7d32`/`#707070` collide with
    forest and urban grays anyway. The with/without-layer diff is the
    reliable instrument here.
- **Fix: `transform="scale(1.9)"`** on all four PointSymbolizers, giving
  ~27px (~2.3mm), matching the legend swatch. Verified mapnik scales the
  image *about the point* (bbox midpoint stays on the feature), so the icon
  is not offset by half the enlargement.
- **Enlarging them then exposed a real collision problem.** At 27-34px the
  branded icons at Palo Alto Caltrain vanished entirely while three isolated
  gray ones blocks away survived — the worst possible outcome. Causes ruled
  out in order:
  - Not this layer's own crowding, and **not feature order**: adding a
    priority `ORDER BY` to the Layer SQL changed the output not at all.
  - It is the **shared collision detector**. The POI symbol layers drawing
    before `bike-parking` (index 52 of 68) have already claimed the space
    around a busy station, and an enlarged icon no longer fits the gaps a
    14px one did.
  - Fixed with `allow-overlap="true" ignore-placement="true"` — the same
    trade-off and the same conclusion as `public-lands-text` in 2026-09-03
    (6): a facility with no icon is worse than an icon on top of a POI dot.
    `ignore-placement` means making these visible costs no other layer its
    labels.
- The `ORDER BY` was kept but **its purpose changed**: under
  `allow-overlap="true"` it no longer decides who appears, only paint order,
  so it is now `DESC` by priority to paint branded icons *over* generic gray
  ones. Documented as such in `opentopomap.xml` so the next reader does not
  assume it is doing collision work.
- Scale settled at 1.9 rather than 2.4 as a balance: 2.4 was unmistakable
  but visibly stacked icons where several distinct facilities sit within a
  block of each other (3 BikeLink banks at Palo Alto). Raising the view's
  dedup radius instead was considered and rejected — merging genuinely
  distinct facilities is a correctness loss, where overlap is only cosmetic.

## 2026-10-30 (4) — Second map (sfbay), scale bars, louder bus numbers

- **Bus route numbers made more prominent and more frequent**
  (`styles-otm/text-bus-routes.xml`): z15 size 10->13px, halo 1.5->2,
  repeat-distance 300->170, minimum-path-length 70->40 (z14 scaled similarly).
  Worth recording *why both* changed: the two pull against each other. A
  bigger label wins more collisions but also blocks more of its neighbours,
  so raising size alone would have *reduced* the number of labels placed --
  the repeat-distance and minimum-path-length cuts are what buy the density
  back. Street names are unaffected, since this layer is still referenced
  after `road-names-text` and therefore still places second.
- **Scale bar on every map** (`scripts/09_add_legend.py`). Drawn *inside* the
  legend panel rather than floating in its own corner, so the two boxes
  cannot collide and there is no second placement decision per map.
  - The conversion is the part worth remembering: the render is spherical
    Mercator, where mercator metres are **not** ground metres. Dividing the
    bbox's mercator width by the pixel width and calling it a scale would
    overstate distances by 1/cos(lat) -- about **26% at this latitude**.
    `ground_metres_per_pixel()` multiplies by cos(centre latitude).
  - Bar length is sized off image width (~5.5%), then rounded down to a
    1/2/5 x 10^n value. Sized off the *panel* first, which produced a ~0.8in
    bar at 300 DPI -- too short to measure against; the panel now widens to
    fit the bar instead. Lands on a 2 km bar on both maps.
  - Also prints the printed ratio (1:47,356 peninsula, 1:47,160 sfbay),
    explicitly qualified "at 300 DPI" since it is only true if the file is
    printed at the size README quotes.
- **Second map, `sfbay`** -- landscape, same pixel count and same ground
  scale as `peninsula`, covering all of San Francisco plus as much of Marin
  and the East Bay as fits. `00_env.sh` now defines `MAPS` plus a
  `MAP_<name>="west south east north width_px height_px legend_corner"` per
  map, and `entrypoint.sh` loops over them.
  - **`BBOX_*` changed meaning**: it is no longer a render extent, it is the
    *union* of all maps, used only for data preparation (water crop, OSM
    extract, DEM tiles, hillshade/relief clip, contours, GTFS filter). This
    is the trap in adding a map: forget to widen `BBOX_*` and delete
    `.done_05_process_dem`/`.done_06_generate_contours`, and the new area
    renders with no hillshade and no contours at all.
  - **sfbay's bounds are not round numbers on purpose.** west/south were
    chosen to just contain SF (its southern border is 37.7045, so south is
    37.700), then east/north were *solved* so mercator-extent / pixel-extent
    equals peninsula's 5.05998 m/px in both axes. That identity is the whole
    reason the two maps share a scale; moving one edge means re-solving the
    opposite one. Verified: 1:47,356 vs 1:47,160, a 0.4% difference coming
    from peninsula's own bbox not being exactly square-pixel.
  - **What re-running cost, and what it didn't**: the OSM extract already
    covered (-122.85, 36.95)-(-121.55, 38.35) and all six SRTM tiles were
    already on disk, so steps 2 and 4 were no-ops. Only hillshade/relief
    (05) and contours (06) needed regenerating. The water polygons also did
    *not* need re-downloading despite step 1 cropping them in place and
    deleting the originals, because `-spat` keeps matching features whole --
    the surviving Pacific/Bay polygon spans (-123.75, 36.47)-(-121.68,
    38.79), verified by point-in-polygon to contain San Pablo Bay,
    Richardson Bay and Suisun. Widening past that *would* mean re-fetching
    ~2GB.
  - **Legend corner is per-map.** bottom-left is open water on peninsula but
    lands on SF's southwest (Lake Merced, Fort Funston) on sfbay -- the one
    part of that frame that must not be covered. sfbay uses bottom-right,
    over the Hayward/Castro Valley hills. Caught by measuring the panel
    rectangle against SF's pixel extent, not by eye.
  - Framing trade-off left as-is: SF sits near the bottom edge (its southern
    border is 223px, ~0.74in printed, above it). Shifting the window south
    would give SF more margin at the cost of Marin and the East Bay, which
    is the opposite of what was asked for.
- The legacy single-render override (`./run.sh --width ... --out ...`) still
  works and still uses the peninsula bbox; `entrypoint.sh` branches on
  whether any arguments were passed.

## 2026-10-30 (3) — Secure bike parking: operator-sourced data, four classes, standard OSM symbol

- **The `bike-parking` layer no longer reads OSM for the branded classes.**
  It now reads a new `secure_bike_parking` view. Reason, measured rather
  than assumed: inside this render's bbox, OSM had **37 of BikeLink's 111**
  facilities tagged as BikeLink (another 33 exist in OSM as plain
  `amenity=bicycle_parking` with nothing naming the operator, and 41 are
  absent outright), and **1 of Bike Hub's 12**. That is why "some BikeLink
  show and some don't, and no Bike Hub at all" — it was never a style bug.
- **New scrape step** (`scripts/08b_fetch_secure_bike_parking.py` +
  `08b_import_secure_bike_parking.sh`, wired into `entrypoint.sh`):
  - *BikeLink*: `bikelink.org/maps/list` embeds its entire dataset as
    HTML-escaped JSON in one `data-maps--list-locations-value` attribute.
    One plain GET, one attribute parse, no JS, no pagination — 745
    facilities nationwide, all with coordinates.
  - *Bike Hub*: their map page is only a Google My Maps iframe; My Maps
    exposes the placemarks as KML at `/maps/d/kml?mid=<mid>&forcekml=1`.
    The `mid` is read out of the iframe rather than hard-coded, so
    re-pointing their map at a new document fails loudly instead of
    silently yielding nothing. 18 placemarks.
  - Neither is a documented API and neither site states a data license, so:
    `--min-features` guards against a silently-gutted layer, fetch failure
    is non-fatal (keeps the previous import), and the step re-runs every
    time rather than being frozen behind a `.done_` marker, since scraped
    data goes stale.
- **Four classes, replacing the old two.** `bikelink` amber `#d98c00`,
  `bikehub` green `#2f7d32`, `bikehub_valet` blue `#1565c0`,
  `other_secure` gray `#707070`.
  - **Valet is not guessed from the name.** "Bike Station" in a name does
    *not* mean valet. The set comes from Bike Hub's own program pages:
    Downtown Berkeley, Fruitvale and Uptown list "Free Valet Parking
    (during staffed hours)" in Services, and Caltrain Downtown SF is
    "Staffed 7am-7pm / Free Valet Bike Parking". MacArthur and Pleasant
    Hill list only BikeLink/Bikeep (Pleasant Hill's staffed operation is
    marked closed), and Caltrain Palo Alto / Menlo Park / Redwood City are
    explicitly "Controlled-access self parking 24/7". Hand-maintained in
    `BIKEHUB_VALET_NAMES` because it comes from prose no machine-readable
    source mirrors.
  - Bike Hub's map also lists facilities it merely *manages*: `BART
    BikeLink - *` are BikeLink locker banks (classed amber) and `BART
    Bikeep - *` are Bikeep smart racks (classed gray), so the green/blue
    classes stay Bike Hub's own.
- **New flex osm2pgsql pass for the gray class**
  (`mapnik/osm2pgsql/bike_parking.lua` + `scripts/03c_import_bike_parking.sh`).
  Needed because gray keys off `bicycle_parking=lockers/shed/building/cage`,
  and that tag is reachable from neither a promoted column nor an hstore
  `tags` column in this import (checked `information_schema`). A second flex
  pass was cheaper than re-running the full classic import with an edited
  style file. Nodes and closed ways only — `amenity=bicycle_parking` as a
  `type=multipolygon` relation is zero in this extract (verified:
  `osm_id < 0` count is 0 against 422 closed ways), so relation handling is
  omitted rather than shipped untested.
- **Dedup is the substance of the new view.** The same physical facility
  routinely appears in two or three sources at once. Drawn raw that is
  stacked icons on one spot, and since `PointSymbolizer` defaults to
  `allow-overlap="false"` an *arbitrary* one wins. The view clusters with
  `ST_ClusterDBSCAN` and keeps the highest-priority class —
  valet > bikehub > bikelink > other_secure — so a staffed valet facility
  that OSM also knows as a plain locker bank reads as valet, not gray.
  `eps := 50` is in SRID 3857 units, inflated ~1.26x (1/cos 37.7°) relative
  to real metres, so about 40 m on the ground; `minpoints := 1` so an
  isolated facility forms its own cluster instead of being dropped as noise.
  The view is dropped before the import and recreated after, because
  `ogr2ogr -overwrite` DROPs the table underneath it.
- **Icons are the standard OSM symbol, and are SVG, not PNG**
  (`symbols-otm/bicycle_parking_{bikelink,bikehub,bikehub_valet,secure}.svg`):
  openstreetmap-carto's `symbols/amenity/bicycle_parking.svg` (CC0, the "P" +
  bicycle glyph) verbatim, with only a `fill` added. Kept as SVG because
  this mapnik build renders SVG PointSymbolizers (verified before
  committing to it) and because a 14px PNG would not hold up at this
  project's 300 DPI print output. Replaces the old 11x11
  `bike_locker.png`/`bike_hub.png`.
- **Legend rasterizes those same SVGs through mapnik.** Pillow cannot
  rasterize SVG and the image has no rsvg/inkscape/ImageMagick, but it has
  python3-mapnik. `render_svg_symbol()` in `09_add_legend.py` renders the
  icon via a throwaway one-point map with `transform="scale(k)"`, so the
  legend swatch is the *same file* the map draws and the two cannot drift.
  It returns None on any failure so a legend is still produced minus that
  swatch, rather than failing the render at the last step.
- Colors now live in three hand-synced places — the SVG `fill`, the comment
  block in `styles-otm/bike-parking.xml`, and `ENTRIES` in
  `09_add_legend.py`. Only the SVG is load-bearing; the other two are
  documentation, kept accurate so a mismatch is visible while editing.

## 2026-10-30 (2) — Rail-substitute bus routes removed

- **The SF Muni bus routes that only substitute for rail service are no
  longer drawn at all**, lines or labels (new
  `sql_not_rail_substitute_bus` entity in `inc/entities.xml.inc`, applied
  to the `WHERE` of both the `bus-routes` and `text-bus-routes` Layer
  queries in `opentopomap.xml`). Six routes, 15 shapes in the current
  feed: NBUS (JUDAH BUS), NOWL (OWL JUDAH), KBUS (INGLESIDE BUS), TBUS
  (THIRD BUS), FBUS (MARKET & WHARVES BUS), LOWL (OWL TARAVAL). Each runs
  the alignment of a Muni Metro line that `styles-otm/trams.xml` /
  `passenger-rail.xml` already draws as rail, so the bus line was a
  second, differently-colored line on top of the rail one carrying no
  extra information.
- **Matched by pattern, not enumerated** (`route_short_name ~* '(BUS|OWL)$'`),
  so a future feed that adds e.g. JBUS/MBUS is covered without another
  edit. **Scoped to `agency_id = 'SF'`** so an unrelated regional operator
  with a route literally named "...BUS" is not swept up — verified against
  the current feed, where the unscoped pattern happens to match these six
  and nothing else, but that is not guaranteed to hold across refreshes.
- Shared as one entity rather than repeated in both queries because the
  line layer and the label layer must agree: filtering only one of them
  would leave either orphaned labels over no line, or an unlabelled line.
- Counts after the change: 1254 -> 1239 line shapes, 1097 -> 1082
  labelled shapes.

## 2026-10-30 — Bus route number labels

- **New `text-bus-routes` layer/style** (`styles-otm/text-bus-routes.xml`,
  new `color_bus_route_text` entity in `inc/entities.xml.inc`, new
  `opentopomap.xml` entity/layer-order reference/Layer): route-number
  labels (`route_short_name`) for the GTFS bus lines drawn by
  `styles-otm/bus-routes.xml`. No data reimport needed —
  `route_short_name` was already selected by the existing `bus-routes`
  Layer, it just wasn't being drawn.
- **Why a separate Style/Layer and not one more symbolizer on
  `bus-routes`**, which would have been the obvious one-line change:
  - *z-order*: the `bus-routes` Layer deliberately sits before
    `roads-casing`/`roads-fill` in the layer order, so bus lines read as
    running *under* the street network. A `TextSymbolizer` added there is
    painted over by the road fills.
  - *collision priority*: Mapnik's label collision detector is shared
    across layers and earlier placements win. Referencing this layer
    immediately after `road-names-text` lets the (much sparser)
    motorway/primary/secondary street names keep their positions, and
    bus numbers take only the space actually left over.
- **Only route_short_name of 1-4 characters is labelled** (the length
  filter in the Layer SQL). The 511 feed's `route_short_name` is NOT NULL
  for all 1254 shapes but is only sometimes a route *number*: 1097 shapes
  carry 1-4 chars ("22", "70X", "280", "ECR"), the other ~150 carry free
  text up to 23 chars ("BPT Shuttle", "ACE Orange", "B - PM Concert",
  "Express 101"), mostly Commute.org and MV shuttles. First render
  labelled all of them and was rejected on inspection: a 14-char string
  eats enough line length to crowd out several real route numbers near
  it, and `repeat-distance` then restamps it along the whole freeway
  corridor. Those routes keep their line, just no label.
- **Placement is deliberately all-or-nothing**: `allow-overlap` left at
  its default `false`, so a number is drawn only where it genuinely fits,
  with `repeat-distance` re-labelling long routes periodically and
  `minimum-path-length` skipping stubs. Useful side effect: the feed
  ships one shape per route *direction*, so most routes have two
  near-identical geometries — the second one's labels collide with the
  first one's and are dropped, so no SQL dedup is needed.
- `color_bus_route_text` is `#a85400`, a darker shade of the `#ff7f00`
  line color, which is far too light to read as 10px text even over a
  white halo. Size/halo left subordinate to street and place names, to
  match the bus lines' own 0.4 stroke-opacity.

## 2026-09-10 — BikeLink/Bike Hub icons

- **New `bike-parking` layer/style** (`styles-otm/bike-parking.xml`, new
  `symbols-otm/bike_locker.png`/`bike_hub.png` icons, new `opentopomap.xml`
  Layer): icons for two specific branded bike-storage operators, found by
  querying this bbox's actual `amenity=bicycle_parking` data for `operator`/
  `brand`/`name` patterns — `operator`/`brand` were already-imported
  columns, no re-import needed. Classified into:
  - "bikelink" — BikeLink electronic bike lockers (`operator`/`brand`/
    `name` ILIKE '%bikelink%'). 37 in this bbox, all points.
  - "bikehub" — Bike Hub, a staffed valet bike-parking operator (`operator`/
    `name` ILIKE '%bike hub%'/'%bikehub%'). Exactly 1 in this bbox — the
    Caltrain Bike Station at 4th & King — and it's a polygon (a building
    footprint), not a point, so the query unions `planet_osm_point` with
    `ST_PointOnSurface(way)` from `planet_osm_polygon` (same reasoning as
    `public-lands-text.xml`: guaranteed on-geometry regardless of shape).
  - Deliberately excludes plain `amenity=bicycle_parking` with no matching
    brand/operator — ~6200 ordinary bike racks in this bbox, not what was
    asked for, and would be pure clutter at this scale.
  - Icons are hand-drawn 11x11px colored squares with a bold white letter
    ("L"/"H"), via a one-off Pillow script (not part of the pipeline —
    matches the existing tiny-icon convention already used for e.g.
    `parking.png`, just with colors/letters not used elsewhere: teal for
    BikeLink, brown/orange for Bike Hub).
  - Zoom range `&maxscale_zoom13; + &minscale_zoom17;` (visible zoom13
    through zoom17), *not* the single z16-17 tier used by similar small
    POI icons elsewhere (e.g. the car-parking icon in
    `symbols-road.xml`) — that tier is deliberately extreme-zoom-only
    upstream, but this project's own default print render is fixed at
    zoom15 (11000x13320px, see README.md), so a z16-17-only Rule would
    never draw at all on the actual output.
  - Known caveat, not fixed: the one Bike Hub point sits almost exactly
    under the 4th & King transfer station's marker (`stations` Layer,
    drawn last/on top of everything by design — see its own
    CUSTOMIZATIONS.md entry) — the much larger station dot visually
    covers the small bike-hub icon there. Only affects this one
    coincidental case; BikeLink icons elsewhere render and are visible
    normally.

## 2026-09-04 — Station clustering: spatial only, not partitioned by name

- **`stations` Layer SQL** (`opentopomap.xml`): `ST_ClusterDBSCAN` was
  `PARTITION BY name`, so it only ever merged points that already shared
  the exact same name string. That missed real multi-agency transfer
  points where each agency names its own platform differently: Muni's
  "4th & King" + a Muni platform literally named "Caltrain" vs.
  Caltrain's own "San Francisco 4th & King Street" (3 points, 2 modes,
  up to 153m apart, 3 different name strings, reported via screenshot as
  still showing multiple dots); Muni's "Church" vs. "Church Street &
  Market Street" (47m apart, same station). Switched to clustering by
  proximity alone (no `PARTITION BY`), and `GROUP BY cluster_id` instead
  of `(name, cluster_id)` since a cluster's points no longer share a
  name — the representative label is now the longest name in the
  cluster (`array_agg(name ORDER BY char_length(name) DESC, name)`),
  which reliably prefers a descriptive name like "San Francisco 4th &
  King Street" or "Church Street & Market Street" over a generic single
  word like "Caltrain" or "Church".
  - Picking `eps`: ran a full pairwise distance scan of every station
    within 500m of another. Largest true same-station gap found: 153m
    (4th & King). Smallest gap between two genuinely different, merely
    adjacent stations: 192.8m ("Laflin Park"/"Rio Vista Junction", a
    heritage railway with closely-spaced distinct named waypoints — not
    the same stop). Set `eps := 170`, comfortably inside that margin on
    both sides. (SFO AirTrain's very tightly-spaced terminal/garage stops
    — some under 150m apart — are already excluded upstream by the
    existing `network != 'SFO AirTrain'` filter, so they didn't factor
    into this.) One near-miss just outside the chosen range, deliberately
    left alone: Caltrain's "Mountain View" and VTA's "Downtown Mountain
    View" light-rail terminus, 182m apart — arguably also a transfer
    point, but wasn't reported as broken and 170 already covers
    everything that was.
  - Verified via re-render + crops at both reported locations: each now
    shows one marker, correctly sized as a transfer station (2 distinct
    modes), while every genuinely-separate nearby stop (Fourth/Brannan,
    2nd & King, Mission Rock, Duboce Avenue & Church Street, Church
    Street & 18th Street, Castro) stayed separate.

## 2026-09-03 (6) — Corrections to the previous entry: dedup direction, and the *actual* reason labels were missing

Two corrections to "(5)" below, both from direct user pushback that turned
out to be right both times.

- **Dedup direction flipped: keep the larger polygon, drop the smaller**
  (`scripts/entrypoint.sh`'s `public_land_polygons` view). The original
  version of this fix kept the smaller, more specifically-named polygon
  (e.g. "Rancho Corral de Tierra") and dropped the larger generic one
  ("Golden Gate National Recreation Area") when they overlap. Told this
  was backwards: the smaller polygon is essentially never a perfect
  subset of the larger one (here, 91.7%, not 100%), so dropping the
  bigger one risks silently erasing whatever sliver of area only the
  bigger one covered — no fill, no border, nothing. Keeping the bigger
  one never drops coverage; the only cost is occasionally losing the
  more specific name in favor of the more general one. Flipped the
  `NOT EXISTS` subquery's comparison and the join alias name (`smaller`
  → `larger`) accordingly.
- **The actual reason so many public-land names weren't rendering: not a
  placement-finding failure, a genuine label collision with this
  terrain's own density** (`styles-otm/public-lands-text.xml`). The
  previous entry concluded (from testing a wildlife refuge polygon) that
  Mapnik's placement logic was failing outright, independent of
  collision, and left it there without a fix. That test case was flawed
  — the specific polygon part tested has its `ST_PointOnSurface` *outside
  this render's bounding box entirely*, so of course nothing showed,
  regardless of placement settings. Retested properly on in-bounds,
  isolated polygons (Golden Gate National Recreation Area, Lake Chabot
  Regional Park): both render correctly and legibly the instant
  `allow-overlap="true"`, with nothing else about the Rule touched, and
  both are still missing at `allow-overlap="false"`. This *is* a
  collision after all — just not with each other, and not a placement
  failure. This bbox's other label layers (contour elevation numbers,
  creek names, spot heights) are dense enough that "never overlap
  anything" leaves almost no legal position for a multi-word park name
  anywhere in frame. Fixed by setting `allow-overlap="true"` on every
  Rule in this Style — a large, prominent, named public-land polygon
  with no label at all is a worse outcome than its label occasionally
  sitting on a thin contour number.
  - `ST_PointOnSurface(way)` (computed in `opentopomap.xml`'s
    `"public-lands-text"` Layer SQL, replacing the raw polygon) is kept
    regardless — it's still a real, independent improvement for the
    ring/donut-shaped and elongated parks in this data, guaranteeing the
    anchor point actually lands on the polygon rather than trusting
    Mapnik's own centroid/interior-point logic, which isn't reliable for
    concave shapes. It just wasn't the fix for *this* symptom.
  - Upstream's `text-natural-poly.xml` nature-reserve name rule
    (`character-spacing="20"` + `wrap-width="100"` at its largest tier)
    is still unexamined/unchanged — flagged in the previous entry,
    still an open question, not touched this round either.

## 2026-09-03 (5) — Recovered ~106 statewide "orphaned" park polygons; fixed a name/operator self-collision

- **`public_land_polygons` view** (new, created in `entrypoint.sh`; consumed
  by `opentopomap.xml`'s `"areas"`/`"public-lands-border"`/
  `"public-lands-text"` Layers, replacing three copies of the same inline
  CASE query): recovers public land that osm2pgsql's classic backend
  routed into `planet_osm_line` instead of `planet_osm_polygon`. Root
  cause, found while investigating why Burleigh H. Murray Ranch State
  Park (a real CA state park) didn't appear on the map at all: it's a
  single *closed* way tagged only `boundary=protected_area` (no
  `landuse`/`leisure` riding along) — and `osm2pgsql/opentopomap.style`
  flags `boundary` as `linear`, not `polygon` (correct for
  `boundary=administrative`, which really is a shared line between
  adjacent areas; wrong for a lone closed way using `boundary` to mean
  "this is one protected area's edge"). osm2pgsql's per-way polygon-vs-
  line decision is driven by tag flags on THAT way, independent of
  whether the way happens to be closed — so it landed in
  `planet_osm_line`, confirmed via `ST_IsClosed(way) = true` on the
  stored line geometry. Queried the whole extract: 106 such ways
  statewide, including several other recognizable state/county parks
  (Portola Redwoods, Sam McDonald, Villa Montalvo, Santa Teresa County
  Park). Rather than change the global `boundary` style flag (risky —
  `boundary=administrative` really does need to stay a line, and
  changing the flag would move *any* closed administrative-boundary way
  into the polygon table too, which nothing currently expects) or triple
  the recovery `UNION` inline in three separate Layer queries, this view
  computes `ST_MakePolygon(way)` for qualifying closed lines
  (`osm_id > 0`, `boundary IN ('protected_area','national_park')`,
  `ST_IsClosed`, `> 3` points) unioned with the normal polygon-table rows,
  once, reused everywhere. Verified: Burleigh H. Murray Ranch now renders
  (regional/olive-green border) at its correct location.
- **Fixed a name+operator label self-collision**
  (`styles-otm/public-lands-text.xml`): a user screenshot showed several
  large parks with *no* label at all, not even the operator. Root cause,
  confirmed by temporarily forcing `allow-overlap="true"` and
  re-rendering (both labels appeared): the separate name-Rule and
  operator-Rule both use `placement="interior"` on the *same* polygon,
  so Mapnik computes the same representative point for both; the old dy
  gap (name at -7, operator at 11, an 18px separation) isn't reliable
  clearance once the name wraps to multiple lines (wrap-width=120 on a
  36-character name like "Golden Gate National Recreation Area" easily
  wraps to 3 lines) — the name's own growing bounding box collides with
  the operator's, and `allow-overlap="false"` (correctly) drops whichever
  is placed second. Fixed by merging name+operator into one
  `TextSymbolizer` using nested `<Format>` elements (one block, one
  placement — structurally can't collide with itself). Two gotchas hit
  along the way: (1) Mapnik requires a `fontset-name`/`face-name` on the
  outer `TextSymbolizer` even when every actual glyph comes from a
  per-Format override — `RuntimeError: Must have face-name or
  fontset-name in style ... TextSymbolizer` otherwise; (2) a bare
  newline between two `<Format>` tags is *not* a literal line break —
  Mapnik parses each `<Format>`'s content as an expression, and raw
  whitespace outside a quoted string is insignificant to that parser, so
  it was silently dropped, jamming name and operator onto one line
  (`"...AreaNational Park Service"`). Fixed the same way
  `housenumbers-poly.xml` already does it elsewhere in this file's
  neighborhood: `"\n" + [operator]`, a quoted string literal
  concatenated via `+`, not raw text. Also checked: a NULL `operator`
  (e.g. San Pedro Valley County Park has none) does *not* produce a
  literal "null" in the output — confirmed via the same allow-overlap
  diagnostic, name rendered alone, cleanly.
  - Correction to the above: initially chalked the still-missing GGNRA
    label up to "label density" (multiple nearby parks competing for
    space) and left it there. User pushed back — correctly — pointing out
    the polygon is huge with plenty of empty interior, so density alone
    didn't hold up. Checked properly: `ST_Area(ST_Intersection(...))`
    showed 91.7% of "Golden Gate National Recreation Area"'s area here is
    covered by "Rancho Corral de Tierra", and 99.9997% of Rancho Corral de
    Tierra is covered by GGNRA — these aren't two nearby parks, they're
    two OSM entities for *the same land* (GGNRA is administratively
    checkerboarded into many overlapping/disjoint named sub-units rather
    than one simple boundary; Rancho Corral de Tierra is one such
    sub-unit). Not just a label bug — `areas.xml`/`public-lands-border`
    were also drawing the same fill/border twice for the same physical
    ground (invisible as a color difference, since both are federal/NPS,
    but doubling effective opacity/stroke). Real fix, in the
    `public_land_polygons` view: drop a polygon if a smaller,
    differently-named public-land polygon covers more than half of it —
    keeps the specific unit (Rancho Corral de Tierra), drops the generic
    shell (GGNRA) wherever this pattern occurs, not just here. Verified
    fast (~90s full rebuild+render, no measurable slowdown from the added
    correlated `NOT EXISTS`/`ST_Intersection` check).
  - After that fix, GGNRA's own duplicate label was correctly gone, but
    Rancho Corral de Tierra *still* didn't show a name — a second,
    different bug. Confirmed via the same allow-overlap diagnostic
    (temporarily true on just our operator-fallback Rule): our "National
    Park Service" operator text rendered fine, upstream's own
    `text-natural-poly.xml` name label for "Rancho Corral de Tierra"
    still did not, even with nothing left to collide with. Root cause is
    inside that upstream file, not anything we added: its largest-tier
    nature-reserve Rule (`way_area > 1E7`, active at z15-17) uses
    `character-spacing="20"` with `wrap-width="100"` — 20px of *extra*
    space between every letter, forced to wrap within a 100px-wide box.
    For a short single word that's a stylistic letter-spread effect; for
    a 24-character name like "Rancho Corral de Tierra" it forces many
    short line-wraps into an extremely tall, narrow text block that
    can't fit inside a long, narrow park shape, so Mapnik's
    `placement="interior"` algorithm fails to find any point at all —
    unrelated to collision. Not fixed (it's upstream's own styling
    choice for nature-reserve names generally, not a bug in anything
    this fork added — reducing `character-spacing` or widening
    `wrap-width` for that tier would change how *every* large nature
    reserve's name renders, not just this one, so flagged rather than
    changed without checking first).
- Declined: extending the public-land Filter to also match
  `leisure=park` (would have caught Golden Gate Park, Presidio, McLaren
  Park, Dolores Park — all currently invisible to this specific
  federal/regional/local-coloring system, though still rendered via
  upstream's generic landuse green fill) — explicitly asked not to.

## 2026-09-03 (4) — Third bike_class: "signed" (legal-only designation), styled as a route

- **`bicycle IN ('designated','yes')` with no cycleway tag split out of
  "shared" into a new third `bike_class`, "signed"** (`opentopomap.xml`'s
  `bike-infrastructure` Layer SQL, `styles-otm/bike-infrastructure.xml`):
  per an explicit ask — a way that's only legally designated for bikes,
  with no paint on the pavement at all, isn't really "shared" in the same
  sense as a sharrow (paint, but no dedicated space); it's closer to a
  named/signed route (you find out about it from a sign, not from
  markings on the road). Styled identically to `bike-routes.xml` (same
  `&color_bike_route;` purple, same dasharray per zoom tier) rather than
  getting its own color, since that's what it functionally is — even
  though the underlying OSM data is completely different (a way tag here,
  vs. a `route=bicycle` relation for `bike-routes.xml`). "shared" (light
  green) is now *only* an actual sharrow
  (`cycleway(:left/:right/:both)='shared_lane'`). No change needed to
  `routes.lua`'s `has_bike_infra()` — it already treated
  `bicycle IN ('designated','yes')` as "has infra" regardless of which
  bucket, so a way in the new "signed" bucket still correctly suppresses
  its own route-relation membership if it's also part of a named route
  (avoiding two purple lines on the same way). Verified via a re-render
  crop at Point Bonita (Marin Headlands): a bicycle=designated fire road
  now renders purple/dashed instead of light green solid.

## 2026-09-03 (3) — cycleway=lane reclassified as dedicated, legend cleanup

- **`cycleway(:left/:right/:both)=lane` moved from "shared" to "dedicated"**
  (`opentopomap.xml`'s `bike-infrastructure` Layer SQL, `osm2pgsql/routes.lua`'s
  comment): per an explicit ask — a painted bike lane is still dedicated
  space for cyclists even without a physical barrier, so it should read
  the same (dark green) as a physically-separated cycle track, not the
  same as a bare sharrow. "shared" (light green) is now only
  `cycleway(:left/:right/:both)='shared_lane'` (an actual sharrow) or
  `bicycle IN ('designated','yes')` with no cycleway tag at all (legal
  permission, no markings). `has_bike_infra()` in `routes.lua` didn't need
  a logic change — it only ever needed "any bike-infra tag at all" to
  decide whether to suppress a way's route-relation membership, not which
  side of the dedicated/shared line it falls on — just a comment update.
  Verified: the Golden Gate Bridge's `cycleway=lane` sidewalk now renders
  dark green (was light green).
- **Legend content pass** (`scripts/09_add_legend.py`): title-cased every
  label; dropped the Water/Forest/Building rows (too generic to be worth
  a legend entry — this fork's changes are about transit/bike/land, not
  about how landcover renders); removed all parenthetical asides
  ("(BART/Caltrain/Muni)", "(GTFS)"); renamed "Named/signed bike route" →
  "Signed Bike Route" and gave it a dotted (not solid) swatch, matching
  its actual dashed rendering more closely than a plain line did; renamed
  the three "Public land — X" rows to "Federal Land"/"Regional Land"/
  "Local Land"; changed their swatches from a flat fully-saturated block
  to an outline in the full color plus a light tint fill of the same
  color (a new `blend_with_white()` helper), matching how they actually
  render (a border at full stroke-opacity plus a low fill-opacity wash —
  see `areas.xml`/`public-lands-border.xml` — rather than a solid block);
  added the contour interval to that row's label ("Contour Line — 10
  Meter Interval", from `scripts/06_generate_contours.sh`'s `gdal_contour
  -i 10`).
- Reminder for next time a `scripts/*.py` file changes: `scripts/` is
  `COPY`'d into the image at *build* time (`Dockerfile`), unlike
  `OpenTopoMap/` which is bind-mounted — a plain `./run.sh` after editing
  a pipeline script silently runs the *old* copy baked into the image.
  Needs `REBUILD=1`. Cost about 10 minutes of confusion this round (the
  legend re-rendered with zero changes visible after a script edit).

## 2026-09-03 (2) — Power lines removed, full bus/bike z-order pass, white road labels, legend

- **Power lines removed too** (`opentopomap.xml`): the previous round only
  disabled the point icons (`power=pole`/`tower`); this also comments out
  the `"powerlines"` Layer (the actual overhead-line ways, `LinePatternSymbolizer`),
  per an explicit follow-up ask to remove power infrastructure from the
  map entirely, not just the point clutter.
- **Full draw-order pass for bus/bike/rail** (`opentopomap.xml`): a
  screenshot showed a bus route visibly breaking at a highway interchange
  — the earlier round only moved `"bus-routes"` to draw before
  `"bike-infrastructure"`/`"bike-routes"`, but left the whole block early
  in the document, still *before* `"railway-bridges"`/`"bridges"`, so road
  bridges were painting over bus routes wherever they crossed one (the
  same class of bug as the earlier SFO passenger-rail case, just for a
  different layer). Moved `"bus-routes"`/`"bike-infrastructure"`/
  `"bike-routes"`/`"ferry-routes"` as a block to right after `"cablecars"`
  — i.e. after every road, rail, and bridge layer. Relative order within
  the block (bus, then bike-infrastructure, then bike-routes) is
  unchanged, so: bikes draw on top of literally everything else in the
  map (including passenger rail, which they previously drew *under*);
  buses draw on top of everything except bikes. Verified via a re-render
  crop at the Alemany Maze interchange (bus line now continuous through
  it) and at a bike-infra/passenger-rail crossing near UCSF Parnassus
  (green bike line now visibly on top of the red rail line, not broken by
  it).
- **Road name label halos for motorway/trunk/primary/secondary/tertiary
  changed from orange/yellow to white** (`styles-otm/road-names-text.xml`):
  these 6 rules had a hardcoded orange (`rgba(253,181,72,*)`) or yellow
  (`rgba(253,253,79,*)`) halo left over from when `&color_roads_1;`/
  `&color_roads_2;` were those colors — missed in the earlier round that
  changed the *road* fill to white, since these are independent literal
  values, not references to the same entities. Every other road class's
  label already used a plain white halo (the `ElseFilter` rules). Changed
  all 6 to white, matching the `ElseFilter` opacity at the same zoom.
- **Legend added** (`Dockerfile` — added `python3-pil` — new
  `scripts/09_add_legend.py`, called from `entrypoint.sh` right after
  rendering): Mapnik has no legend renderer and this pipeline has no other
  image-compositing tool, so this opens the finished PNG with Pillow and
  draws swatches + labels directly onto a corner (bottom-left by default —
  lands over open water for this bbox). Covers this fork's own additions
  (rail, bike infra/routes, bus routes, public land classes) plus a
  handful of base OpenTopoMap elements for scale (contour, water, forest,
  building). Colors in `ENTRIES` are hand-kept in sync with the style
  files/entities, not computed from them — re-check both if a color
  changes. `Image.MAX_IMAGE_PIXELS` explicitly disabled since the default
  Pillow decompression-bomb guard would otherwise warn (this render) or
  outright raise (the larger `--width 16000 --height 19350` render
  mentioned in the README) on our own legitimately-large file.

## 2026-09-03 — Power-pole dots removed, building opacity lowered, bike/bus draw order, crossing icon removed, white highways

- **Power poles/towers no longer rendered** (`opentopomap.xml`, "powertowers"
  Layer commented out): identified as the small black-square dots showing
  up at regular intervals along nearly every street in a screenshot — US
  urban OSM data often maps `power=pole` as an individual node per utility
  pole, dense enough along ordinary streets to look like a repeating tick
  pattern rather than individually meaningful icons. `power=tower`
  (transmission pylons) went with it rather than splitting the layer —
  same category of clutter for this map. `powerlines.xml`/the "powerlines"
  Layer (the actual overhead-line ways) is untouched.
- **Building opacity lowered further** (`styles-otm/buildings.xml`):
  fill-opacity 0.5 → 0.3, stroke-opacity 0.5 → 0.2 (was fully opaque
  upstream, an earlier round set both to 0.5).
- **Bike lines draw on top of bus lines** (`opentopomap.xml`): moved the
  `"bus-routes"` Layer to before `"bike-infrastructure"`/`"bike-routes"`
  in document order (previously after, meaning bus was drawing over bike
  on any shared road).
- **"X" icon at railway level crossings removed** (`styles-otm/railway-points.xml`):
  emptied the `Style` (was one `Rule`, `railway=level_crossing` →
  `railway_crossing.png`) rather than removing the `Layer`/entity, since
  `railway-points` is still referenced elsewhere in `opentopomap.xml`'s
  layer order.
- **Yellow highways/trunk/primary/secondary/tertiary → white, matching
  every other road class** (`inc/entities.xml.inc`): `&color_roads_1;`/
  `&color_roads_2;` changed from `#f7e761` to `white` — residential/
  unclassified/etc. roads have always used literal `"white"` directly in
  `roads-fill.xml`/`roads-casing.xml` rather than one of these shared
  entities, so this makes every road class consistent. Road-class
  hierarchy for the bigger classes now comes entirely from stroke-width
  and casing color/width, the same way it already worked for smaller
  classes — there's no longer a fill-color cue distinguishing a motorway
  from a residential street, only width/casing.

## 2026-09-03 — Fixed border offset direction, SFO rail-bridge bug; reverted line offset; darker greens

- **Public-land border offset was backwards** (`styles-otm/public-lands-border.xml`):
  the previous round computed the correct inward direction using
  PostGIS/GEOS's own `ST_OffsetCurve` convention (positive = left of a
  CCW ring's direction of travel = inside) and assumed Mapnik's
  `LineSymbolizer offset` follows the same sign convention. It doesn't —
  confirmed by rendering, a positive offset pushed the border *outside*
  each polygon instead. Flipped to `offset="-2.5"`. Didn't chase down
  *why* the sign differs (Mapnik's AGG-based offsetter using the opposite
  convention vs. GEOS, or a geographic/raster y-axis flip) — the comment
  in that file now says explicitly not to re-derive the sign from the
  PostGIS convention, verify against a render instead.
- **Passenger-rail line was drawing under rail-bridge casing at SFO**
  (`opentopomap.xml`): the `"railway-bridges"`/`"railway-bridges-layer2"`
  layers (tie-mark casing for any `railway=*` way with `bridge != 'no'`)
  were positioned *before* `"passenger-rail"` in the document — draw
  order is `<Layer>` element order, so wherever BART/Caltrain/Muni
  actually crosses on a bridge, the bridge casing painted over the bold
  red line. Moved `"passenger-rail"` to draw after both railway-bridges
  layers (but still before `"bridges"`, the *road*-bridge layer — a road
  overpass legitimately crossing over rail underneath it should still
  win). Verified: the SFO crop that previously showed a broken/gapped red
  line now shows it unbroken through the interchange.
- **Reverted the bike-infrastructure/bus-routes lateral offset**
  (`styles-otm/bike-infrastructure.xml`, `styles-otm/bus-routes.xml`):
  offsetting both to opposite sides so a same-road bus route and "shared"
  bike lane would read as parallel lines had two problems on reflection:
  it shifts *every* line off the true centerline all the time, not just
  where an overlap actually exists, and an offset by itself doesn't
  distinguish "these two overlap" from "these two happen to run near each
  other" — it's not an overlap indicator, just a fixed cosmetic shift.
  Both layers are back to centered, unoffset lines.
  - Options considered for actually surfacing overlap, not yet
    implemented: (1) `comp-op="multiply"` (or `darken`) on one of the two
    LineSymbolizers — overlapping strokes blend into a visibly different
    combined color/darkness without moving either line, cheap, but only
    reveals overlap where the two geometries are pixel-exact (bus GTFS
    shapes are independently-digitized and don't share vertices with OSM
    bike-infra ways, so near-miss-but-not-exact overlaps might not blend
    cleanly at all zoom levels); (2) precompute an actual overlap table —
    `ST_DWithin(bus_shape, bike_infra_way, ~5m)` buffered intersection,
    similar in spirit to the bike-route/infra suppression from the
    previous round but necessarily spatial (not a way-id match) since
    GTFS geometries aren't OSM ways — and render the overlapping portion
    as a third, explicitly-styled category (e.g. a distinct color or a
    two-tone dashed line) instead of inferring it visually. (2) actually
    answers "is there a way to identify the places where they overlap" —
    yes, spatially, and it's a one-time precompute like the border/route
    work above, not expensive per render. Neither implemented pending a
    decision on which tradeoff is worth it.
- **Bike infrastructure colors darkened** (`inc/entities.xml.inc`):
  `&color_bike_dedicated;` `#1a5c1a` → `#0e4d0e`, `&color_bike_shared;`
  `#8fce6a` → `#5a9c3a` — the previous round's light green (shared) read
  as too pale/washed out next to the rest of the palette.

## 2026-09-02 — Solid bike infra, route/infra overlap suppression, parallel offsets, inset land borders

- **Bike infrastructure lines now solid** (`styles-otm/bike-infrastructure.xml`):
  "shared" was dashed teal; dash vs. solid was reading as "uncertain vs.
  certain" when the actual distinction (dedicated/shared) is already
  carried by color. Both classes solid now.
- **Named bike routes no longer double-draw over their own infrastructure**
  (`osm2pgsql/routes.lua`, new `has_bike_infra()`): a route=bicycle relation
  can run over a way that's *also* tagged as dedicated/shared
  infrastructure (mirrors the exact CASE logic in
  `bike-infrastructure.xml`'s Layer SQL) — previously both layers drew a
  line on that same geometry. Fixed at the way level, in Lua, before the
  row ever reaches `route_ways`: `process_way` now drops a way's
  contribution to a relation's `routes`/`refs`/`names`/etc. lists when
  `info.route == 'bicycle'` and the way itself qualifies as infrastructure;
  if that empties the list entirely (no other route survives, e.g. no rail
  route on the same way), the row isn't added at all. Verified via SQL: a
  join of `route_ways` (bicycle) against `planet_osm_line` on matching
  `osm_id`/`way_id` with the infra CASE conditions repeated returns 0 rows.
  Deliberately way-level, not a spatial/buffered join against nearby-but-
  distinct ways — that's the precise definition of "this is literally the
  same line drawn twice," and avoids an expensive `ST_Union`/`ST_Difference`
  over tens of thousands of ways. A route running alongside (not on) a
  separate physical cycletrack way still shows both — that's two adjacent
  lines, not one doubled line, and arguably useful information (route
  exists, but so does separate infra).
- **Parallel offset where a bus route and a "shared" bike lane share a
  road** (`styles-otm/bike-infrastructure.xml`, `styles-otm/bus-routes.xml`):
  both "shared" bike infra and GTFS bus shapes are typically drawn on a
  road's own centerline (no separate geometry), so they'd previously stroke
  directly on top of each other. Mapnik's `LineSymbolizer offset` attribute
  (perpendicular shift in px, positive = left of the line's own digitised
  direction) now pushes bike infra to one side (negative, scaled from -1.5
  at z12-13 to -2.5 at z15-17) and bus routes to the other (positive, same
  magnitudes) — wherever both exist they read as two parallel lines instead
  of a blended one. Applied to "dedicated" bike infra too, for consistency,
  though it's usually a separate way already.
- **Public-land borders no longer double up at shared edges**
  (`styles-otm/areas.xml`, new `styles-otm/public-lands-border.xml`,
  `opentopomap.xml`): previously a 5px stroke centered on each polygon's
  own boundary, so two adjacent polygons of different `land_class` (e.g. a
  federal park next to a regional one) each contributed a centered stroke
  along the *same* shared line — half of each stroke bled onto the
  neighboring polygon, and the two overlapped into one thick blob with
  neither color clearly winning. Fixed by moving the border into its own
  layer, normalizing every polygon's exterior ring to counter-clockwise
  (`ST_ForcePolygonCCW`) and drawing it with `LineSymbolizer offset="2.5"`
  (half the stroke width) — for a CCW ring, walking it forward always has
  the polygon's interior on the left, a standard geometric fact independent
  of this data, so a positive offset reliably pushes the *entire* stroke
  width inside the polygon, starting at the true boundary and going inward,
  instead of straddling it. `areas.xml` now does fill only. Verified two
  ways: (1) computationally — `ST_OffsetCurve(ring, 2.5)` on a CCW-forced
  polygon falls inside it, `ST_OffsetCurve(ring, -2.5)` falls entirely
  outside; (2) visually — cropped the actual Golden Gate National
  Recreation Area (federal) / Lincoln Park (local) shared boundary and
  confirmed two distinct thin inset lines (brown, light green) instead of
  one doubled stroke. Known limitation: doesn't handle holes correctly (an
  interior ring is CW after CCW-forcing the exterior, so the same
  positive-offset convention would push a hole's border outward instead of
  into the annulus) — not worth the complexity for how rarely a public-land
  polygon here has one.

## 2026-09-02 — Bike infra recolored, Caltrain cyan-line bug fixed

- **Bike infrastructure recolored** (`inc/entities.xml.inc`): dedicated
  (`&color_bike_dedicated;`) changed from blue `#0066cc` to dark green
  `#1a5c1a`; shared (`&color_bike_shared;`) changed from cyan-teal `#00b3b3`
  to light green `#8fce6a`. Supersedes the "solid blue"/"dashed teal"
  description in the entry below. Named bike routes stay purple
  (`&color_bike_route;`, unchanged) and are drawn as a separate layer on top
  of the infrastructure line where a route happens to run along infra —
  both are meaningful (one says "this pavement has a bike facility", the
  other says "this is also a signed route") and are expected to overlap.
- **Caltrain corridor had a phantom cyan line drawn its full length**
  (`opentopomap.xml`, `bike-infrastructure` layer SQL): root cause was a
  previously-undocumented osm2pgsql *classic*-backend behavior — because
  `route` is an imported column (`osm2pgsql/opentopomap.style`), the classic
  backend synthesizes extra `planet_osm_line` rows for `type=route`
  relations, one per relation, with `osm_id = -relation_id` (negative). This
  is the same mechanism upstream's own `ferry-routes` layer already relies
  on, just never previously interacting badly with anything else. Caltrain's
  route relation carries `bicycle=yes` (standard PT tagging — "bikes allowed
  on board", not "this is a bike facility"), which matched the
  bike-infrastructure query's `bicycle IN ('designated','yes')` "shared"
  condition, drawing a shared-bike-colored line down the entire synthesized
  relation geometry — i.e. the whole Caltrain line. Fixed by adding
  `osm_id > 0` to the query's `WHERE`, excluding all synthetic route-relation
  rows from this layer (real ways always have positive `osm_id`). Verified:
  a scoped count of legitimate bike-infra ways within 15m of the Caltrain
  corridor stayed at 361 after the fix (only the one bogus negative-`osm_id`
  row was excluded), and a re-render's Millbrae/SFO crop confirmed the line
  is gone. General lesson: any query against `planet_osm_*` that filters on
  an imported relation-only tag (like `route`, or anything else opted into
  via the `.style` file) should exclude `osm_id < 0` unless it specifically
  wants that relation-synthesis behavior, the way `ferry-routes` does.

## 2026-09-02 — Bike/bus routes, label z-order, and a new data source (GTFS)

- **Label z-order fixed**: `station-labels`/`stations` layer moved to the
  very end of `opentopomap.xml` (already was for one round, but bridges/
  roads were still drawing after it before this — see git log). Station
  labels/markers at SFO and Colma were being covered by highway bridge
  structures drawn later in the document.
- **Passenger-rail filtering now authoritative** (`osm2pgsql/routes.lua`,
  new): switched the "is this red" decision from guessing off
  `railway=*`/`service=*` tags to actual OSM `type=route` relation
  membership, via a new osm2pgsql *flex*-backend pass (the "newer backend")
  run alongside the existing classic-backend import. A way is only in a
  `route=train/subway/light_rail/tram` relation if trains actually run
  there in revenue service — this is what excludes yard tracks, tail/
  turnback tracks past a terminus, and freight-only sidings, all of which
  the old service-tag heuristic missed when they had no `service` tag at
  all (reported at: BART north of Balboa Park, past Sunnydale/Chinatown-
  Rose Pak termini, freight near North Fair Oaks). Verified via SQL: 722
  passenger-route subway ways vs. 1229 total subway-tagged ways in the full
  dataset, and specific no-service-tag ways confirmed excluded.
  Cable cars are excluded from the red styling specifically (not via
  `electrified=no` alone, which also matches legitimate diesel trains —
  Amtrak, ACE, SMART, Niles Canyon — but via `routes='tram' AND
  electrified='no'`, scoped to just the tram case).
- **Stations consolidated** (`stations.xml`, replaces
  `symbols-stations.xml`): removed the white-square/rect/subway-logo
  `PointSymbolizer` icons entirely (circles only), and merged marker +
  label drawing into one clustered query (`ST_ClusterDBSCAN` by name within
  400m) so a transfer station (e.g. Millbrae: separate BART and Caltrain
  points a few meters apart) gets exactly one dot and one label instead of
  one per agency's point. Transfer-station detection is systematic, not a
  hardcoded list: classify each point's mode (bart/light_rail/mainline)
  from its own tags, a cluster is a transfer station when it contains more
  than one distinct mode — this correctly flags Millbrae even though BART
  and Caltrain are both "heavy rail" sized the same.
- **Bike infrastructure vs. bike routes — two different kinds of OSM data**,
  rendered as two independent layers (see the reply to "explain the
  categorization" for the full breakdown):
  - `bike-infrastructure.xml` (new): way-level tags on the classic-backend
    gis db — `highway=cycleway`/`cycleway(:left/:right/:both)=track` etc. =
    "dedicated" (solid blue); `cycleway=lane/shared_lane`,
    `bicycle=yes/designated` on an ordinary road = "shared" (dashed teal).
    Added `cycleway`/`cycleway:left`/`:right`/`:both` as new osm2pgsql
    columns. Verified: 14073 dedicated, 59346 shared ways in this data.
  - `bike-routes.xml` (new): named/signed `route=bicycle` *relations*, from
    `route_ways` (the same flex pass as passenger rail — extended to also
    process bicycle routes). A route relation only records "this street is
    part of route X"; the street itself might carry no bike tag at all, so
    this genuinely can't come from way tags. Purple dashed.
- **Bus routes from GTFS, not OSM** (`bus-routes.xml`, new): OSM's own
  `route=bus` relations exist but are inconsistently maintained compared to
  agencies' actual schedule data, so this pulls the 511.org regional GTFS
  feed instead (all Bay Area operators in one feed, needs a free API token
  from 511.org/open-data/token, passed as `GTFS_511_TOKEN` — never
  committed to a file in this repo, see `scripts/08_import_gtfs.sh` and
  `run.sh`). `scripts/gtfs_to_geojson.py` converts `routes.txt`/
  `trips.txt`/`shapes.txt` into one GeoJSON LineString per (route, shape),
  filtered to bbox, bus only (`route_type=3`); imported via `ogr2ogr` into
  its own `gtfs_bus_routes` table (not through osm2pgsql at all — this
  isn't OSM data). One flat low-opacity orange, so corridors with several
  overlapping routes read as visually busier even before real frequency
  data (a later step: compute trips/hour from `stop_times.txt`).
- Two Mapnik/PostGIS quirks worth remembering: (1) a `<Parameter
  name="table">` SQL string can't end in its own trailing `WHERE` after the
  closing paren — mapnik's postgis plugin appends its own bbox `WHERE way
  && ...` directly onto whatever string it's given, so a filter on a
  computed column needs an extra level of subquery nesting; (2) XML (and
  therefore every style file here) disallows `--` inside comments, unlike
  a lot of prose/code-comment conventions — use an em dash instead. Hit
  both multiple times this round.

## 2026-09-02 — Transit visibility, road colors, building transparency

- **Rail bold red** (`inc/entities.xml.inc` new `&color_rail;` entity,
  `styles-otm/railways.xml`, `styles-otm/trams.xml`): all passenger rail
  (Caltrain `railway=rail`, BART `railway=subway`, Muni Metro
  `railway=light_rail`, Muni streetcars `railway=tram`) now draws with a
  bold `#e31a1c` red line under the existing black tie-mark pattern, at
  every zoom level that pattern appears. Also added a `subway`+`tunnel=yes`
  rule that upstream didn't have at all — BART tunnel segments would have
  rendered as nothing. Service tracks (yard/spur/siding), narrow_gauge/
  funicular, and disused rail were left alone (not passenger transit).
- **Stations more prominent** (`styles-otm/symbols-stations.xml`,
  `styles-otm/railway-points.xml`, `opentopomap.xml` railway-points query):
  added a red circle marker behind every station icon (Caltrain squares/
  rects, BART subway icons), scaled icons up ~1.4-1.7x, bumped station-name
  label size 9→12. Also added a name label for BART stations, which upstream
  didn't render at all for `railway=station AND subway`-tagged points — had
  to add `name` to that layer's SQL query (`opentopomap.xml`), it wasn't
  being selected.
- **Roads: one yellow, not orange+yellow** (`inc/entities.xml.inc`):
  `&color_roads_1;` (was `#f59729` orange, used for motorway/trunk/primary)
  set equal to `&color_roads_2;` (`#f7e761` yellow, used for secondary/
  tertiary). One-entity change since both colors were already centralized.
- **Buildings 50% transparent** (`styles-otm/buildings.xml`): added
  `fill-opacity="0.5"` to all three solid-fill zoom tiers and `opacity="0.5"`
  to the z17 pattern fill. Outlines (`LineSymbolizer`) left solid — the
  dense building fill at print scale was reading as near-solid black blocks.

## 2026-09-02 — Public/protected land visibility (Option A of 3 — see below)

- **Protected land now shows regardless of tagging style**
  (`styles-otm/areas.xml`, `opentopomap.xml` "areas" layer query): upstream
  only outlined `leisure=nature_reserve` polygons. Checked actual data in
  this bbox — Midpen/MROSD preserves (Windy Hill, El Corte de Madera,
  Purisima Creek, Rancho San Antonio...) and NPS/GGNRA land (Phleger Estate,
  Rancho Corral de Tierra, Marin Headlands) mostly use
  `boundary=protected_area`/`national_park` instead, sometimes *without*
  `leisure=nature_reserve` — those were invisible before. Now matches
  either, added a light olive fill (was outline-only — some preserves, e.g.
  marsh/wetland reserves, have no forest/grass cover tag to render green
  from otherwise), and widened the layer's SQL `WHERE` since some polygons
  (e.g. Golden Gate National Recreation Area itself) have neither
  `landuse` nor `leisure` set and were being excluded from the query
  entirely, not just unstyled.
- **Name + manager labels** (new `styles-otm/public-lands-text.xml` +
  `public-lands-text` layer): every polygon matched above gets its `name`
  and, smaller beneath, `operator` (e.g. "Midpeninsula Regional Open Space
  District").
- This was "Option A" (outline+fill+label, no data reimport needed since
  `boundary`/`operator`/`name` were already imported columns) of three
  options discussed. Two follow-ups not yet done, pick if wanted:
  - **Option B**: color-code by manager (NPS/GGNRA vs. Midpen vs. state
    parks vs. county/city) instead of one olive color for everything —
    doable with the same data via `operator ILIKE` pattern rules, no
    reimport, but operator string spelling is inconsistent in OSM (e.g. two
    different capitalizations of "California Department of Fish and
    Wildlife" showed up in this data) so some rules would need multiple
    patterns per agency.
  - **Option C**: import `protect_class`/`designation` tags (not currently
    columns — needs adding to `osm2pgsql/opentopomap.style` + re-running the
    import step) for IUCN-style categorization instead of free-text
    operator matching. More correct, marginal gain over B for this specific
    region given B already tests out reasonably clean.

## 2026-09-02 — Transit/building/public-lands refinements (round 2)

- **Dropped the black tie-mark pattern** (`styles-otm/railways.xml`,
  `styles-otm/railway-bridges.xml`): the previous round left it drawing
  under the new red line; removed entirely for passenger rail (redundant
  once the line is bold red on its own). Service/narrow_gauge/funicular/
  disused untouched.
- **Cable cars excluded from red** (`styles-otm/trams.xml`): SF's cable cars
  (Powell-Mason/Powell-Hyde/California St) and the historic streetcars
  (Muni E/F heritage lines) are both `railway=tram` — the only distinguishing
  tag is `electrified` (cable cars: `no`; streetcars: `contact_line`), found
  by dumping raw tags with `osmium getid` on an unnamed tram way and noticing
  `gauge=1067`/`electrified=no` vs. the named "Muni E" way's `gauge=1435`/
  `electrified=contact_line`. Added `electrified` as a new osm2pgsql column
  (`osm2pgsql/opentopomap.style`, reimported) and to every Layer query using
  the `trams` StyleName (`roads`, `bridges`, `bridges-layer2`,
  `bridges-layer3` in `opentopomap.xml`).
- **AirTrain stops excluded** (`styles-otm/symbols-stations.xml`): SFO
  AirTrain stops are `railway=station station=light_rail`, tagged
  identically to real Muni Metro/VTA stations except for
  `network='SFO AirTrain'`. Added `network` as a new osm2pgsql column,
  selected it in the `symbols-stations` layer query, filtered AirTrain out.
- **Caltrain sized to match BART** (`styles-otm/symbols-stations.xml`): split
  the one generic "any non-BART station" tier into two — Caltrain (heavy
  rail, `station` tag is null) now uses the same marker/icon sizes as BART's
  `railway-points.xml`; Muni Metro/VTA light rail (`station='light_rail'`)
  keeps the smaller size from the previous round.
- **Rail draws on top of roads/buildings** (`opentopomap.xml`): moved the
  `"railways"` `<Layer>` block from just before `"roads-lowzoom"` to just
  after `"roads"` — draw order in Mapnik XML is `<Layer>` element order in
  the document (a separate, unrelated ordering from the entity/include list
  near the top of the file, which only controls where `<Style>` text gets
  inserted and turned out not to matter for this). Still before all
  `railway-points`/`text-*` label layers, so labels stay on top.
- **Building outlines also 50% transparent** (`styles-otm/buildings.xml`):
  previous round only did `fill-opacity`; added `stroke-opacity="0.5"` too.
- **Public lands color-coded by manager type, not one flat color**
  (`inc/entities.xml.inc` new `&color_land_federal/regional/local;`,
  `styles-otm/areas.xml`, `styles-otm/public-lands-text.xml`,
  `opentopomap.xml` "areas" + "public-lands-text" queries): this is Option B
  from the previous round, computed as a `land_class` SQL `CASE` on
  `operator ILIKE` patterns (federal: NPS/USFWS/BLM/USFS; regional: Midpen/
  CA State Parks/East Bay Regional Park District/CA Fish & Wildlife; else
  local) — federal is brown, regional olive, local muted teal-green.
  Also imported `protect_class`/`designation` (Option C) to check whether
  any known public land in this bbox lacks both `boundary=protected_area`/
  `national_park` *and* `leisure=nature_reserve` (the two tags our filter
  already matches on) — **checked, it doesn't**: every polygon with
  `protect_class`/`designation` set in this data already has one of those
  two tags too, and every polygon whose `operator` names a park agency
  (Midpen, NPS, state parks, regional park districts) already has one of
  them as well. So the columns are imported and available, but didn't
  expand what's shown — the operator-based color-coding was the actual
  value-add here, not protect_class.
- Multi-line SQL in a `<Parameter name="table">` broke mapnik's postgis
  plugin geometry-column auto-detection (regex-based, apparently line-
  sensitive) — hit `RuntimeError: PostGIS: geometry name lookup failed`
  until the two new `CASE` queries were collapsed to one line each, matching
  every other query in the file.

## How to extend this

- **Colors/widths/opacity** → edit the relevant `styles-otm/*.xml` file
  directly, or add/edit an entity in `inc/entities.xml.inc` if it's a value
  used in more than one place (grep for the color hex first to check).
- **New data not currently imported** (e.g. a tag not selected by any
  `<Layer>` query) → need to (1) confirm the tag is a column in
  `osm2pgsql/opentopomap.style` (add it if not), (2) re-run the pipeline's
  osm2pgsql import step, (3) add/extend a `<Layer>`'s SQL in `opentopomap.xml`
  to select it, (4) reference it in a `styles-otm/*.xml` symbolizer.
- Re-render after any `styles-otm/*.xml` or `opentopomap.xml` edit — no data
  reimport needed unless you touched step "new data" above.
- Commit each logical change separately on `custom-style` with a message
  matching the bullet style above, then add a dated entry here.
