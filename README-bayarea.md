# OpenTopoMap Peninsula — custom large-format print render

A Dockerized pipeline that forks [der-stefan/OpenTopoMap](https://github.com/der-stefan/OpenTopoMap)'s
Mapnik style and renders it to a single fixed-area PNG (no tile server —
no renderd/mod_tile/Apache), at print resolution with individual hiking trails
visible. Renders **two maps** at the same size and the same ground scale:
`peninsula` (portrait, Golden Gate to south of Mountain View) and `sfbay`
(landscape, all of San Francisco plus as much of Marin and the East Bay as
fits). Both get a legend and a scale bar.

## Layout

- This repo is a fork of upstream OpenTopoMap (`mapnik/`, `www/`, ... are the
  upstream style files; edit the style here). The Bay Area pipeline lives at
  the repo root alongside it, so `run.sh` mounts the repo root itself as
  `/opt/OpenTopoMap`. The upstream README is `README.md`; this file is
  `README-bayarea.md`.
- `Dockerfile`, `scripts/` — the pipeline: fetch OSM + elevation data, import
  into PostGIS, generate hillshade/relief/contours, render.
- `run.sh` — build + run entry point.
- `data/`, `output/` — generated at runtime, gitignored (also `mapnik/data/`, `mapnik/dem/`,
  the mount points `run.sh` creates).

## Prerequisites

Uses the `colima` docker context (there's no Docker Desktop here; the plain
`default` context doesn't reach a running daemon). `run.sh` passes
`--context colima` explicitly, so it won't touch whatever context your shell
normally uses — override with `DOCKER_CTX=default ./run.sh` if your setup
differs. The `colima` profile's VM needed bumping from its default 2GB to
8GB memory (`colima stop && colima start --memory 8`) — `osmium extract`
OOM-killed at 2GB against the 1.3GB California PBF, even with its low-memory
`--strategy simple`. Note this is the plain `colima` profile, not the
separate `colima-oam` one — left that alone since it's your dedicated
tcx/Kubernetes environment.

## Quickstart

```bash
./run.sh
```

First run does, in order (each step is skipped on subsequent runs via a marker
file in the `otm-work` docker volume — `docker exec` in and `rm /opt/work/.done_*`,
or `docker volume rm otm-work` to redo everything):

1. Download + crop global water polygon shapefiles to the bbox (~1-2GB download, one-time).
2. Download the Geofabrik California `.osm.pbf` and `osmium extract` it to the bbox.
3. `osm2pgsql` import into Postgres (`gis` db), classic backend.
3b. A second osm2pgsql pass, *flex* backend (`osm2pgsql/routes.lua`), against
    the same db/pbf — builds `route_ways` from OSM route relations (passenger
    rail identification, named bike routes). See CUSTOMIZATIONS.md.
4. Download SRTM elevation tiles for the bbox (AWS Open Data "Skadi" tiles, no auth).
5. Build one hillshade + one color-relief GeoTIFF from the DEM (see note below).
6. Generate contour lines with `gdal_contour`, import into a second `contours` db.
7. (optional, needs `GTFS_511_TOKEN`) Download the 511.org regional GTFS feed,
   import bus route shapes. Silently skipped without a token — see below.
8. Render `mapnik/opentopomap.xml` once per map in `$MAPS` to
   `output/<name>.png` (`peninsula.png`, `sfbay.png`).
9. Draw a legend panel **and scale bar** onto each PNG (`scripts/09_add_legend.py`,
   needs `python3-pil` — `REBUILD=1` if you're updating from an image built
   before this step existed). Edit the `ENTRIES` list in that script to
   add/remove/re-color legend rows; they're hand-kept in sync with the
   style files, not computed from them.

### Bus routes (optional)

The bus-routes layer needs a free API token from
[511.org/open-data/token](https://511.org/open-data/token) (instant signup,
just an email). Export it before running — it's read from your shell
environment and passed through by `run.sh`, never written to a file in this
repo:

```bash
export GTFS_511_TOKEN=your-token-here
./run.sh
```

Without it, that one layer is skipped and everything else renders normally.

Expect step 1-2 to take a while on first run (large one-time downloads);
steps 3-7 are fast for a bbox this size. Total is minutes, not the hours/days
the full-planet tile-server setup takes.

```bash
# re-render only (after a style edit), even bigger output:
./run.sh --width 16000 --height 19350 --out /opt/output/peninsula_huge.png

# after editing the Dockerfile or scripts/:
REBUILD=1 ./run.sh
```

Default output is **two** PNGs, both ~36x44in @ 300 DPI and both at the same
ground scale (~4.0 m per pixel, about 1:47,300 printed):

| map | pixels | orientation | covers |
|---|---|---|---|
| `peninsula.png` | 11000x13320 | portrait | Golden Gate to south of Mountain View, coast to bay shore |
| `sfbay.png` | 13320x11000 | landscape | all of SF; Marin incl. Mt Tamalpais/Stinson Beach; Richmond/Berkeley/Oakland/Orinda |

See "Known gaps" below for why that specific size, and don't go much below
~3500px wide for either bbox or roads/some landuse silently disappear. Verified at full res: individual named hiking trails (checked
Kings Mountain / Huddart / Redwood Park) render as distinct dashed lines,
separate from contours and roads, with SAC-scale-based styling.

Map extents are set in `scripts/00_env.sh` as `MAPS` plus one
`MAP_<name>="west south east north width_px height_px"` per map. `BBOX_*` in
the same file is **not** a render extent any more — it is the union of every
map, used only for data preparation (water crop, OSM extract, DEM tiles,
hillshade/relief clip, contour generation, GTFS filter). If you add or widen a
map, widen `BBOX_*` to match and delete the `.done_05_process_dem` /
`.done_06_generate_contours` markers, or the new area renders with no
hillshade and no contours.

Note `MAP_sfbay`'s bounds are not round numbers on purpose: south was chosen
to just contain San Francisco, then north was solved so that
mercator-extent / pixel-extent matches `MAP_peninsula` exactly, which is what
makes the two maps share a scale. Moving the north or south edge means
re-solving the other. The window was then shifted 20% of its width west to
trade East Bay coverage for Marin — a pure longitude shift preserves the
mercator width exactly, so panning east/west costs the shared scale nothing.

The legacy single-render override still works and still uses the peninsula
bbox:

```bash
./run.sh --width 16000 --height 19350 --out /opt/output/peninsula_huge.png
```

Both current extents sit inside data already on disk, so changing them again
to anywhere else in the Bay Area needs no new downloads:

- The OSM extract covers (-122.85, 36.95) to (-121.55, 38.35) — wider than
  either map, and wider than `BBOX_*` — so step 2 does not need re-running.
  It also still reuses the already-downloaded Geofabrik California PBF.
- All six SRTM tiles covering the union (N36-N38 x W122-W123) are already
  fetched, so step 4 is a no-op.
- The global water polygons were cropped in place by step 1 and the originals
  deleted, but `-spat` keeps matching features *whole*, and the Pacific/Bay
  polygon that survived spans (-123.75, 36.47) to (-121.68, 38.79) — verified
  to contain San Pablo Bay, Richardson Bay and Suisun. Widening past *that*
  would mean re-downloading ~2GB, since the uncropped originals are gone.

So widening a map generally means re-running only steps 5 and 6. Delete the
`.done_*` markers for the steps you want to redo (`docker run --rm -v
otm-work:/opt/work --entrypoint bash otm-bayarea -c 'rm /opt/work/.done_NN_*'`),
or `docker volume rm otm-work` to redo everything including OSM extract/import.

## One simplification vs. the real OpenTopoMap

Upstream's style has a separate hillshade/relief GeoTIFF per zoom level
(`hillshade-5000.tif`, `hillshade-1000.tif`, ... `hillshade-30m-jpeg.tif`),
built from progressively coarser DEM resamples — that pyramid exists to keep
a live tile server fast at every zoom. We only render one fixed image at one
scale, so `scripts/05_process_dem.sh` builds a single hillshade/relief pair
and symlinks it under every filename the style looks for. It's currently
built at 30m (native SRTM resolution for this bbox — going finer would just
be interpolated, not real detail) and clipped to the render bbox + 3km buffer
rather than the full downloaded-tile extent, which keeps a resolution bump
like this fast (seconds, not minutes) even though the pixel count is ~9x
what the original 90m Bay-Area-wide version used.

## Customizing colors and style

Everything is plain Mapnik XML under `mapnik/styles-otm/*.xml`
(no CartoCSS compile step needed — edit and re-render). `opentopomap.xml`
`<!DOCTYPE>` includes each file as an XML entity, then references it in the
layer order lower in the file.

- **Colors/line widths/fonts**: edit the relevant `styles-otm/*.xml`
  directly, e.g. forest fill color in `styles-otm/landuse.xml`
  (`PolygonSymbolizer fill="..."`), contour line color/width in
  `styles-otm/contours.xml` (`LineSymbolizer stroke="#c45700"`), road casing
  colors in `styles-otm/roads-casing.xml`. Shared colors used across files
  live as XML entities in `mapnik/inc/entities.xml.inc`
  (e.g. `&color_roads_1;`) — change one place to re-color everything that
  references it.
- **Which features are drawn**: comment out the `&layer-name;` reference in
  `opentopomap.xml`'s main layer-order list (around line 95-167) to drop an
  entire feature class — e.g. remove `&powerlines;` and `&powertowers;` to
  hide transmission lines, or `&housenumbers-point;`/`&housenumbers-poly;`
  to hide house numbers. For finer control (e.g. "show only primary+ roads"),
  edit the SQL in the `<Layer>`'s `<Parameter name="table">` further down in
  the same file — it's a `(SELECT ... FROM planet_osm_line WHERE ...) AS x`
  subquery you can add conditions to.
- Every layer/rule is scale-gated with `&maxscale_zoomN;`/`&minscale_zoomN;`
  entities (also in `entities.xml.inc`). `07_render.py` prints the scale
  denominator it renders at (stderr) — use that to know which zoom bucket's
  rules are actually active for your bbox/output-size combination, since only
  rules in the active bucket will show.
- Re-run `./run.sh` after any style edit — it only re-renders (step 7), it
  won't redo the data import.

No ticket-branch convention applies here (this isn't a NetOps/tcx repo) —
work on the `custom-style` branch. `origin` is the `marty-larocque/OpenTopoMap`
fork; `upstream` is `der-stefan/OpenTopoMap`.

## Known gaps

- `opentopomap.xml` also queries a third database, `lowzoom`, for
  continent/world-scale generalized geometry that upstream builds from a
  full-planet import (`mapnik/tools/update_lowzoom.sh`) — out of scope here.
  `scripts/setup_lowzoom_stub.sh` creates empty stub tables with the right
  columns so `mapnik.load_map()` (which eagerly opens *every* datasource at
  parse time, including ones whose scale rules won't end up active) doesn't
  crash. **This matters more than it sounds**: below ~3500px wide for this
  bbox, `scale_denominator` lands above ~200,000 (zoom10-11), where roads,
  railways, borders, and some landuse are *entirely* sourced from `lowzoom`
  (empty) instead of the real `gis` data — streets just don't appear. The
  default 11000px render sits at `scale_denominator≈18,080` (zoom15), deep in
  the bucket backed by real data — confirmed by inspecting full-resolution
  crops (Millbrae/Burlingame hills, Kings Mountain/Huddart Park). Two things
  stay missing regardless of render size: bay/lake/strait name labels and
  natural-area (park/mountain range) name labels — those specific two tables
  are queried directly regardless of zoom. Populate them yourself (see
  `mapnik/tools/`) if you want them.
- Two custom SQL functions (`getpitchicon`, `viewpointdirection`) and one
  column (`otm_isolation`) that upstream's preprocessing scripts
  (`pitchicon.sql`, `viewpointdirection.sql`, `update_isolations.sh`) install
  are stubbed as always-NULL in `setup_gis_stub_functions.sh` /
  `entrypoint.sh`, for the same "load_map needs it to exist" reason. Cost:
  sport-pitch icons and viewpoint-direction arrows render blank; peak symbols
  aren't sized/ordered by topographic isolation.
- Elevation data (AWS "Skadi" SRTM tiles) includes negative values over the
  Pacific/the Bay itself (real bathymetry, not corrupt nodata — verified via
  `gdalinfo -stats`), so contour lines currently extend underwater too,
  matching upstream's own behavior (its style doesn't filter `ele < 0` either).

Everything else has been build- and run-tested end to end against real
renders (an initial Bay-Area-wide pass, then this Peninsula/print-resolution
one) — see git history / the scripts for what broke along the way and how
it was fixed: Debian's `pg_ctlcluster` vs. plain `pg_ctl`, `python3-mapnik`'s
actual plugin-registration API, `osmium extract` memory (bumped the `colima`
VM to 8GB), swapping `phyghtmap` for `gdal_contour` (the former has multiple
GDAL-3/numpy incompatibilities), and this mapnik build having no proj4/EPSG
support at all (`07_render.py` does its own lon/lat → spherical-Mercator
math instead of `mapnik.ProjTransform`).

## Inspecting a huge render

`output/peninsula.png` at the default size is ~150MB — most image viewers
choke or take forever. To check a specific area at full resolution without
opening the whole thing, crop with `gdal_translate` (unambiguous top-left
pixel origin, unlike `sips --cropOffset` which is center-relative with a
flipped y-axis and easy to get wrong):

```bash
docker --context colima run --rm -v "$(pwd)/output:/opt/output" --entrypoint bash otm-bayarea -c \
  'gdal_translate -of PNG -srcwin XOFF YOFF 3000 3000 /opt/output/peninsula.png /opt/output/crop.png'
```
