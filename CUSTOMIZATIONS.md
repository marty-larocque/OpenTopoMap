# Customizations vs. upstream (der-stefan/OpenTopoMap)

Living changelog for this fork. Each entry: what changed, in which file(s),
and why — the git log has the diffs, this has the *reasoning*, which the
diffs alone won't tell future-you. Newest first. Each change is also marked
inline in the file it touches with a `<!-- CUSTOMIZATION: ... -->` comment
pointing back here.

Branch: `custom-style` (off `master`, which tracks upstream).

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
