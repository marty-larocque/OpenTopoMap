-- CUSTOMIZATION: new file. osm2pgsql *flex* backend script (the "newer
-- backend" — classic osm2pgsql, used for everything else in this pipeline,
-- can only assemble type=multipolygon relations; it drops type=route
-- relations entirely, tags and all). Run as a SEPARATE osm2pgsql pass
-- against the same "gis" database as the classic-backend import — this only
-- adds the one new `route_ways` table below, it doesn't touch/replace
-- planet_osm_*.
--
-- Why this exists: OSM's route=train/subway/light_rail/tram relations only
-- ever include ways that trains actually run on in revenue service — yard
-- tracks, tail/turnback tracks past a terminal, and freight-only sidings
-- are never members. That makes relation membership the authoritative
-- signal for "should this track be the bold red passenger-rail color",
-- replacing the old heuristic (service=yard/spur/siding, which missed
-- tail tracks and freight spurs with no service tag at all).
--
-- Also used for route=bicycle (named/signed bike routes) — the equivalent
-- problem: a bike route can run over an ordinary street with no bike-
-- specific tag on the way at all, only the relation says it's part of the
-- route. See ../../CUSTOMIZATIONS.md.
--
-- API note: osm2pgsql 1.6's flex Lua API has no object:as_linestring() (that
-- was added in a later release) — geometry for a way/node/area table column
-- is filled in automatically by add_row() as long as you don't set it
-- yourself, and this works the same whether add_row() is called during the
-- normal pass or during "stage 2" relation reprocessing. Confirmed against
-- osm2pgsql's own 1.6.0-tagged flex-config/route-relations.lua example.

local tables = {}

tables.route_ways = osm2pgsql.define_way_table('route_ways', {
    { column = 'routes',      type = 'text' },   -- comma-joined distinct route= values
    { column = 'refs',        type = 'text' },
    { column = 'names',       type = 'text' },
    { column = 'networks',    type = 'text' },
    { column = 'operators',   type = 'text' },
    { column = 'electrified', type = 'text' },   -- way's own tag, for the cable-car carve-out
    { column = 'tunnel',      type = 'text' },   -- way's own tag
    { column = 'geom',        type = 'linestring' },
})

-- way_id -> { relation_id -> {route=, ref=, name=, network=, operator=} }
local w2r = {}

local RELEVANT_ROUTES = {
    train = true, subway = true, light_rail = true, tram = true, bicycle = true,
}

-- Rail route relations (route=train/subway/light_rail/tram) should only
-- apply to ways that are themselves a real railway of a matching family.
-- Safety net for cases like SFO AirTrain, which could plausibly be tagged
-- route=train on its relation while the ways are railway=monorail.
local RAIL_ROUTES = { train = true, subway = true, light_rail = true, tram = true }
local RAIL_WAY_TAGS = { rail = true, preserved = true, subway = true, light_rail = true, tram = true }

-- Mirrors the *union* of the dedicated+shared classification in
-- ../styles-otm/bike-infrastructure.xml's Layer SQL (opentopomap.xml) —
-- this only needs "does this way have any bike-infrastructure tag at
-- all", not which of the two classes it falls into, so it doesn't need to
-- change if that dedicated/shared boundary does (e.g. cycleway=lane
-- moving from "shared" to "dedicated"). A
-- route=bicycle relation just says "this way is part of route X" — it
-- doesn't mean the way itself has no bike facility. Where the way tags
-- *also* say it does, drawing the named-route line on top would just be a
-- second line directly on top of the infrastructure one, so we drop the
-- 'bicycle' contribution from route_ways for that way entirely (see
-- process_way below) and let bike-infrastructure.xml carry it instead.
local LANE_TAGS = { lane = true, shared_lane = true }
local function has_bike_infra(tags)
    if tags.highway == 'cycleway' then
        return true
    end
    if tags.cycleway == 'track' or tags['cycleway:left'] == 'track'
        or tags['cycleway:right'] == 'track' or tags['cycleway:both'] == 'track' then
        return true
    end
    if (tags.highway == 'path' or tags.highway == 'footway' or tags.highway == 'bridleway')
        and tags.bicycle == 'designated' then
        return true
    end
    if LANE_TAGS[tags.cycleway] or LANE_TAGS[tags['cycleway:left']]
        or LANE_TAGS[tags['cycleway:right']] or LANE_TAGS[tags['cycleway:both']] then
        return true
    end
    if tags.bicycle == 'designated' or tags.bicycle == 'yes' then
        return true
    end
    return false
end

function osm2pgsql.select_relation_members(relation)
    if relation.tags.type == 'route' and RELEVANT_ROUTES[relation.tags.route] then
        return { ways = osm2pgsql.way_member_ids(relation) }
    end
end

function osm2pgsql.process_relation(object)
    if object.tags.type ~= 'route' or not RELEVANT_ROUTES[object.tags.route] then
        return
    end
    for _, member in ipairs(object.members) do
        if member.type == 'w' then
            if not w2r[member.ref] then
                w2r[member.ref] = {}
            end
            w2r[member.ref][object.id] = {
                route = object.tags.route,
                ref = object.tags.ref,
                name = object.tags.name,
                network = object.tags.network,
                operator = object.tags.operator,
            }
        end
    end
end

local function uniq_join(values)
    local seen = {}
    local out = {}
    for _, v in ipairs(values) do
        if v and v ~= '' and not seen[v] then
            seen[v] = true
            out[#out + 1] = v
        end
    end
    table.sort(out)
    return table.concat(out, ',')
end

function osm2pgsql.process_way(object)
    local d = w2r[object.id]
    if not d then
        return
    end

    local has_rail_route = false
    for _, info in pairs(d) do
        if RAIL_ROUTES[info.route] then
            has_rail_route = true
        end
    end
    if has_rail_route and not RAIL_WAY_TAGS[object.tags.railway] then
        return
    end

    local way_has_bike_infra = has_bike_infra(object.tags)

    local routes, refs, names, networks, operators = {}, {}, {}, {}, {}
    for _, info in pairs(d) do
        if not (info.route == 'bicycle' and way_has_bike_infra) then
            routes[#routes + 1] = info.route
            refs[#refs + 1] = info.ref
            names[#names + 1] = info.name
            networks[#networks + 1] = info.network
            operators[#operators + 1] = info.operator
        end
    end

    if #routes == 0 then
        -- Every route membership for this way was a 'bicycle' route
        -- suppressed above (no rail route membership survived either,
        -- otherwise routes wouldn't be empty) — nothing left to record.
        return
    end

    -- No "geom" key here — add_row() fills in the way's own geometry
    -- automatically for a define_way_table() table.
    tables.route_ways:add_row({
        routes = uniq_join(routes),
        refs = uniq_join(refs),
        names = uniq_join(names),
        networks = uniq_join(networks),
        operators = uniq_join(operators),
        electrified = object.tags.electrified,
        tunnel = object.tags.tunnel,
    })
end
