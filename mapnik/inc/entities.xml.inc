<!ENTITY % settings SYSTEM "settings.xml.inc">
<!ENTITY postgis-settings SYSTEM "postgis-settings.xml.inc">
<!ENTITY fontset-settings SYSTEM "fontset-settings.xml.inc">
<!ENTITY srs900913 "+proj=merc +a=6378137 +b=6378137 +lat_ts=0.0 +lon_0=0.0 +x_0=0.0 +y_0=0 +k=1.0 +units=m +nadgrids=@null +no_defs +over">
<!ENTITY srsmercator "+proj=merc +datum=WGS84 +over">
<!ENTITY srs4326 "+init=epsg:4326">

<!ENTITY maxscale_zoom0 "<MaxScaleDenominator>250000000000</MaxScaleDenominator>">
<!ENTITY maxscale_zoom1 "<MaxScaleDenominator>500000000</MaxScaleDenominator>">
<!ENTITY minscale_zoom1 "<MinScaleDenominator>200000000</MinScaleDenominator>">
<!ENTITY maxscale_zoom2 "<MaxScaleDenominator>200000000</MaxScaleDenominator>">
<!ENTITY minscale_zoom2 "<MinScaleDenominator>100000000</MinScaleDenominator>">
<!ENTITY maxscale_zoom3 "<MaxScaleDenominator>100000000</MaxScaleDenominator>">
<!ENTITY minscale_zoom3 "<MinScaleDenominator>50000000</MinScaleDenominator>">
<!ENTITY maxscale_zoom4 "<MaxScaleDenominator>50000000</MaxScaleDenominator>">
<!ENTITY minscale_zoom4 "<MinScaleDenominator>25000000</MinScaleDenominator>">
<!ENTITY maxscale_zoom5 "<MaxScaleDenominator>25000000</MaxScaleDenominator>">
<!ENTITY minscale_zoom5 "<MinScaleDenominator>12500000</MinScaleDenominator>">
<!ENTITY maxscale_zoom6 "<MaxScaleDenominator>12500000</MaxScaleDenominator>">
<!ENTITY minscale_zoom6 "<MinScaleDenominator>6500000</MinScaleDenominator>">
<!ENTITY maxscale_zoom7 "<MaxScaleDenominator>6500000</MaxScaleDenominator>">
<!ENTITY minscale_zoom7 "<MinScaleDenominator>3000000</MinScaleDenominator>">
<!ENTITY maxscale_zoom8 "<MaxScaleDenominator>3000000</MaxScaleDenominator>">
<!ENTITY minscale_zoom8 "<MinScaleDenominator>1500000</MinScaleDenominator>">
<!ENTITY maxscale_zoom9 "<MaxScaleDenominator>1500000</MaxScaleDenominator>">
<!ENTITY minscale_zoom9 "<MinScaleDenominator>750000</MinScaleDenominator>">
<!ENTITY maxscale_zoom10 "<MaxScaleDenominator>750000</MaxScaleDenominator>">
<!ENTITY minscale_zoom10 "<MinScaleDenominator>400000</MinScaleDenominator>">
<!ENTITY maxscale_zoom11 "<MaxScaleDenominator>400000</MaxScaleDenominator>">
<!ENTITY minscale_zoom11 "<MinScaleDenominator>200000</MinScaleDenominator>">
<!ENTITY maxscale_zoom12 "<MaxScaleDenominator>200000</MaxScaleDenominator>">
<!ENTITY minscale_zoom12 "<MinScaleDenominator>100000</MinScaleDenominator>">
<!ENTITY maxscale_zoom13 "<MaxScaleDenominator>100000</MaxScaleDenominator>">
<!ENTITY minscale_zoom13 "<MinScaleDenominator>50000</MinScaleDenominator>">
<!ENTITY maxscale_zoom14 "<MaxScaleDenominator>50000</MaxScaleDenominator>">
<!ENTITY minscale_zoom14 "<MinScaleDenominator>25000</MinScaleDenominator>">
<!ENTITY maxscale_zoom15 "<MaxScaleDenominator>25000</MaxScaleDenominator>">
<!ENTITY minscale_zoom15 "<MinScaleDenominator>12500</MinScaleDenominator>">
<!ENTITY maxscale_zoom16 "<MaxScaleDenominator>12500</MaxScaleDenominator>">
<!ENTITY minscale_zoom16 "<MinScaleDenominator>5000</MinScaleDenominator>">
<!ENTITY maxscale_zoom17 "<MaxScaleDenominator>5000</MaxScaleDenominator>">
<!ENTITY minscale_zoom17 "<MinScaleDenominator>2500</MinScaleDenominator>">
<!ENTITY maxscale_zoom18 "<MaxScaleDenominator>2500</MaxScaleDenominator>">
<!ENTITY minscale_zoom18 "">

<!-- CUSTOMIZATION: was orange #f59729 for motorway/trunk/primary vs. yellow
     #f7e761 for secondary/tertiary, then unified to one yellow, now white
     to match every other road class (residential/unclassified/etc., which
     have always used literal "white" directly in roads-fill.xml/
     roads-casing.xml rather than one of these entities). Road-class
     hierarchy for motorway/trunk/primary/secondary/tertiary now comes
     entirely from stroke-width and casing color/width, not fill color —
     same as it always did for smaller road classes. See
     ../../../CUSTOMIZATIONS.md -->
<!ENTITY color_roads_1 "white">
<!ENTITY color_roads_2 "white">
<!ENTITY color_roads_c "#aaaaaa">

<!-- CUSTOMIZATION: bold red underlay for all passenger rail (rail/subway/
     light_rail/tram) so BART/Caltrain/Muni read clearly. See ../../../CUSTOMIZATIONS.md -->
<!ENTITY color_rail "#e31a1c">

<!-- CUSTOMIZATION: public/protected land, color-coded by manager type
     (computed as land_class in the areas/public-lands-text layer SQL).
     See ../../../CUSTOMIZATIONS.md -->
<!ENTITY color_land_federal "#8b5a2b">
<!ENTITY color_land_regional "#4a7c1f">
<!ENTITY color_land_local "#5b8a6b">

<!-- CUSTOMIZATION: bike infrastructure (physically dedicated vs. shared
     with motor traffic) and named/signed bike routes. See ../../../CUSTOMIZATIONS.md -->
<!ENTITY color_bike_dedicated "#0e4d0e">
<!ENTITY color_bike_shared "#5a9c3a">
<!ENTITY color_bike_route "#8e44ad">

<!-- CUSTOMIZATION: GTFS bus routes (511.org regional feed). See ../../../CUSTOMIZATIONS.md -->
<!ENTITY color_bus_route "#ff7f00">
<!-- CUSTOMIZATION: darker shade of &color_bus_route; for the route-number
     labels in styles-otm/text-bus-routes.xml; the line color itself is
     too light to read as 10px text, even over a white halo. -->
<!ENTITY color_bus_route_text "#a85400">

<!-- CUSTOMIZATION: SQL predicate shared by the "bus-routes" and
     "text-bus-routes" Layers in opentopomap.xml, excluding the SF Muni bus
     routes that exist only to substitute for rail service on a line that is
     already drawn as rail by styles-otm/trams.xml / passenger-rail.xml.
     Six routes, 15 shapes in the current feed: NBUS (JUDAH BUS), NOWL (OWL
     JUDAH), KBUS (INGLESIDE BUS), TBUS (THIRD BUS), FBUS (MARKET & WHARVES
     BUS) and LOWL (OWL TARAVAL). Drawing them duplicates the rail line
     underneath with a second, differently-colored line for no added
     information. Matched by pattern rather than enumerated so a future feed
     adding e.g. JBUS/MBUS is covered too; scoped to agency_id='SF' so an
     unrelated operator with a route literally named "...BUS" elsewhere in
     the region is not caught by it. -->
<!ENTITY sql_not_rail_substitute_bus "NOT (agency_id = 'SF' AND route_short_name ~* '(BUS|OWL)$')">
