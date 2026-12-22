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
