-- CUSTOMIZATION: new file. osm2pgsql *flex* backend script for secure bike
-- parking, run as a separate pass against the same "gis" database as the
-- classic-backend import (same arrangement as routes.lua -- see that file's
-- header for why a second pass is harmless; it only adds its own tables and
-- never touches planet_osm_*).
--
-- Why this exists: the gray "other secure parking" class needs
-- bicycle_parking=lockers/shed/building, and the classic backend's
-- default.style does not promote `bicycle_parking` to a column. Nor is there
-- an hstore `tags` column on planet_osm_point/polygon in this import, so the
-- value is simply not reachable from SQL -- confirmed by querying
-- information_schema. The alternatives were re-running the full classic
-- import with an edited style file (slower, and rewrites every
-- planet_osm_* table) or this: a cheap extra pass that emits only what the
-- bike-parking layer needs.
--
-- Deliberately NOT the source for the branded BikeLink/Bike Hub classes.
-- Measured against BikeLink's own published list inside this render's bbox,
-- OSM had 37 of 111 BikeLink facilities tagged as such, and 1 of 12 Bike
-- Hub facilities -- so those two classes come from the operators' own sites
-- via scripts/08b_fetch_secure_bike_parking.py instead. This pass covers
-- everything else: lockers, sheds and cages that no brand filter would find.
--
-- API note: this targets osm2pgsql 1.6's flex API. As in routes.lua, add_row()
-- fills in geometry automatically for a *node* table. An *area* table does
-- NOT: a `geometry`-typed column there needs an explicit transformation or
-- 1.6 aborts with "Missing geometry transformation for column 'geom'" (hit
-- and fixed during development), hence the `geom = { create = 'area' }` in
-- process_way below.

local tables = {}

-- Two tables rather than one because 1.6's flex API fills geometry per table
-- type; the view in entrypoint.sh unions them, taking ST_PointOnSurface of
-- the areas so the mapnik layer sees a single set of points.
tables.osm_secure_bike_parking_points = osm2pgsql.define_node_table(
    'osm_secure_bike_parking_points', {
    { column = 'bicycle_parking', type = 'text' },
    { column = 'operator',        type = 'text' },
    { column = 'brand',           type = 'text' },
    { column = 'name',            type = 'text' },
    { column = 'access',          type = 'text' },
    { column = 'fee',             type = 'text' },
    { column = 'capacity',        type = 'text' },
    { column = 'geom',            type = 'point' },
})

tables.osm_secure_bike_parking_areas = osm2pgsql.define_area_table(
    'osm_secure_bike_parking_areas', {
    { column = 'bicycle_parking', type = 'text' },
    { column = 'operator',        type = 'text' },
    { column = 'brand',           type = 'text' },
    { column = 'name',            type = 'text' },
    { column = 'access',          type = 'text' },
    { column = 'fee',             type = 'text' },
    { column = 'capacity',        type = 'text' },
    { column = 'geom',            type = 'geometry' },
})

-- What counts as "secure": an enclosed structure you cannot simply lift a
-- bike out of. Plain racks/stands/bollards (the ~6200 ordinary
-- amenity=bicycle_parking features in this bbox) are deliberately excluded --
-- this layer is about secure storage, not bike parking in general.
--   lockers  - individual enclosed lockers (what BikeLink sells)
--   shed     - an enclosed shed/cage, usually access-controlled
--   building - parking inside a dedicated building
--   lockable_cage / cage - non-standard but in local use for the same thing
local SECURE = {
    lockers = true,
    shed = true,
    building = true,
    lockable_cage = true,
    cage = true,
}

local function row(object, geom)
    return {
        geom = geom,
        bicycle_parking = object.tags.bicycle_parking,
        operator = object.tags.operator,
        brand = object.tags.brand,
        name = object.tags.name,
        access = object.tags.access,
        fee = object.tags.fee,
        capacity = object.tags.capacity,
    }
end

local function is_secure(tags)
    return tags.amenity == 'bicycle_parking' and SECURE[tags.bicycle_parking]
end

function osm2pgsql.process_node(object)
    if is_secure(object.tags) then
        tables.osm_secure_bike_parking_points:add_row(row(object))
    end
end

function osm2pgsql.process_way(object)
    -- Closed ways only. amenity=bicycle_parking as a type=multipolygon
    -- relation effectively does not occur in this data (checked: zero in the
    -- extract), so relation handling is deliberately omitted rather than
    -- carried as untested code.
    if object.is_closed and is_secure(object.tags) then
        tables.osm_secure_bike_parking_areas:add_row(row(object, { create = 'area' }))
    end
end
