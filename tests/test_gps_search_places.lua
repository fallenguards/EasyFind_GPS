-- Tests for MapSearch:PlacesForQuery (MapSearch/Search/Results.lua): the
-- search bar's place rows, which the GPS window's search lists too, kept by
-- the map tab's choices (2026-10-26: the bar's leave creatures out).

local H = require("Harness")
local env = H.newEnv()
local ns = H.newNs(env)
ns.MapSearchSearch = ns.MapSearchSearch or {}
H.loadModule("MapSearch/Search/Results.lua", env, ns)
local MapSearch = ns.MapSearch

local tests = {}

local function Row(name, mapID, category)
    return { name = name, nameLower = name:lower(), mapID = mapID, category = category }
end

-- The bar's pass (pooled rows) and its nearest-of-a-category lookup, stood in for.
local function WithBar(pass, nearest, fn)
    local saved = { MapSearch.SearchForUI, MapSearch.GetCategoryResultsForUI, ns.MapSearchData, MapSearch.ZoneOnlyForCategory }
    -- The map tab's "This zone only" per category (MapSearch/Main.lua), by category here.
    MapSearch.ZoneOnlyForCategory = function(category)
        local only = env.EasyFind.db.mapZoneOnly
        return only and (only.all == true or only[category] == true) or false
    end
    MapSearch.SearchForUI = function(_, _, filters)
        pass.filters = filters
        local out = {}
        for i, r in ipairs(pass) do out[i] = { data = r, score = 100 - i } end
        return out
    end
    MapSearch.GetCategoryResultsForUI = function(_, category, maxN, respectFilters, localOnly)
        -- A lookup may run a pass of its own, rewriting the pooled rows.
        for _, r in ipairs(pass) do r.name = "overwritten" end
        return nearest(category, maxN, respectFilters, localOnly)
    end
    ns.MapSearchData = { KEYWORD_TO_CATEGORY = { ["herbalism trainer"] = "prof_herbalism" } }
    fn()
    MapSearch.SearchForUI, MapSearch.GetCategoryResultsForUI, ns.MapSearchData = saved[1], saved[2], saved[3]
    MapSearch.ZoneOnlyForCategory = saved[4]
end

function tests.placesForQuery_nearestOfTheKindFirstThenThePass()
    env.EasyFind.db.mapZoneOnly = nil
    local tabFilters = { npcs = true }
    env.EasyFind.db.mapTabFilters = tabFilters
    local trainer = Row("Herbalism Trainer", 84, "prof_herbalism")
    local pass = { Row("Telurinon Moonshadow", 56, "npc"), Row("Herbalism Trainer", 84, "prof_herbalism") }
    WithBar(pass,
        function(category, maxN, respectFilters)
            H.assertEq(category, "prof_herbalism")
            H.assertEq(maxN, 3)
            H.assertTrue(respectFilters == tabFilters, "the map tab's choices, not the bar's")
            return { trainer }
        end,
        function()
            local rows = MapSearch:PlacesForQuery("Herbalism Trainer")
            H.assertEq(#rows, 2, "the trainer once, the NPC after it")
            H.assertEq(rows[1].name, "Herbalism Trainer")
            H.assertEq(rows[2].name, "Telurinon Moonshadow", "the pass is copied before the lookup reuses it")
            assert(rows[1] ~= trainer, "rows are copies")
            H.assertTrue(pass.filters == tabFilters, "the pass kept by the map tab's choices")
        end)
    env.EasyFind.db.mapTabFilters = nil
end

function tests.placesForQuery_localScopeKeepsTheKindToThisZone()
    if not H.CoreAtLeast("4.1.0") then return end
    env.EasyFind.db.mapZoneOnly = { all = true }
    WithBar({ Row("Herbalism Trainer", 1, "prof_herbalism"), Row("Herbalist", 84, "vendor") },
        function(_, maxN, _, localOnly)
            H.assertEq(maxN, 8)
            H.assertEq(localOnly, true)
            return { Row("Herbalism Trainer", 84, "prof_herbalism") }
        end,
        function()
            local rows = MapSearch:PlacesForQuery("herbalism trainer")
            H.assertEq(#rows, 2, "the other zone's trainer stays out")
            H.assertEq(rows[1].mapID, 84)
            H.assertEq(rows[2].name, "Herbalist")
        end)
    env.EasyFind.db.mapZoneOnly = nil
end

function tests.placesForQuery_plainQueryIsThePass()
    WithBar({ Row("Stormwind City", 84, "zone") }, function() error("no category named") end, function()
        local rows = MapSearch:PlacesForQuery("stormwind")
        H.assertEq(#rows, 1)
        H.assertEq(rows[1].name, "Stormwind City")
    end)
end

-- The GPS window lists the map tab's places, never a search of its own
-- (2026-12-05: the window took the bar's rows, the map tab ran its own,
-- and the two lists differed).
function tests.gpsSearch_usesTheMapTabsPlaces()
    local f = assert(io.open(H.Path("GPS.lua"), "r"))
    local src = f:read("*a")
    f:close()
    local body = src:match("function GPS%.SearchPlaces%(q, onDone%)(.-)\nend")
    assert(body, "GPS.SearchPlaces not found")
    assert(body:find("MapTab.Results(q,", 1, true), "GPS.SearchPlaces must list MapTab.Results' rows")
    assert(body:find("MapTab.ResultsSliced(q,", 1, true), "and its sliced search where the map tab has it")
    assert(not body:find("BuildResults", 1, true), "GPS.SearchPlaces runs a search of its own")
end

-- Every search box goes through GPS.SearchPlaces: the window's box ran
-- BuildResults itself after SearchPlaces was moved onto the map tab's
-- search, so the two lists still differed (2026-12-05).
function tests.everySearchBox_usesSearchPlaces()
    local f = assert(io.open(H.Path("GPS.lua"), "r"))
    local src = f:read("*a")
    f:close()
    local outside = src:gsub("function GPS%.SearchPlaces%(q, onDone%).-\nend\n", "")
    assert(not outside:find("BuildResults", 1, true), "a GPS.lua search runs MapSearch.BuildResults outside GPS.SearchPlaces")
    local run = src:match("frame%.RunSearch = function%(%)(.-)\n    end\n")
    assert(run and run:find("GPS.SearchPlaces(q, Show)", 1, true), "the window's search box lists GPS.SearchPlaces' rows")
end

-- Under the player's map: its own places first, then the world's, then towns.
function tests.gpsSearch_listsThisMapsPlacesFirst()
    local genv = H.newEnv()
    local gns = H.newNs(genv)
    local seen
    gns.MapTab = { Results = function(q, mapID)
        seen = { q, mapID }
        return {}, { { name = "Inn", mapID = 1454 } }, { { name = "Other Inn", mapID = 1411 } }
    end }
    genv.C_Map = { GetBestMapForUnit = function() return 1454 end }
    local f = assert(io.open(H.Path("GPS.lua"), "r"))
    local src = f:read("*a")
    f:close()
    local towns = src:match("(local function WithTowns%(q, results%).-\nend)\n")
    local search = src:match("(GPS%.placeHits = {}.-\nfunction GPS%.SearchPlaces%(q, onDone%).-\nend)")
    assert(towns and search, "WithTowns and GPS.SearchPlaces found")
    local chunk = "local towns\nlocal mergedHits, listedNames = {}, {}\n" .. towns .. "\n" .. search .. "\nreturn GPS"
    genv.GPS, genv.ns, genv.wipe = { AddRideHits = function() end }, gns, function(t) for k in pairs(t) do t[k] = nil end return t end
    local GPS = assert(load(chunk, "=GPS.lua SearchPlaces", "t", genv))()
    local rows = GPS.SearchPlaces("inn")
    H.assertEq(seen[2], 1454, "searched under the player's map")
    H.assertEq(rows[1].name, "Inn")
    H.assertEq(rows[2].name, "Other Inn")
    -- The map tab's sliced search where it has one: the rows come to onDone.
    gns.MapTab.ResultsSliced = function(q, mapID, onDone)
        seen = { q, mapID }
        onDone({}, { { name = "Inn", mapID = 1454 } }, { { name = "Other Inn", mapID = 1411 } })
    end
    local got
    H.assertEq(GPS.SearchPlaces("inn", function(hits) got = hits end), nil, "nothing returned: onDone has them")
    H.assertEq(seen[2], 1454, "sliced, under the player's map")
    H.assertEq(got[1].name, "Inn")
    H.assertEq(got[2].name, "Other Inn")
end

local pass, fail, failures = H.runSuite("GPS search places", tests)
return { pass = pass, fail = fail, failures = failures }
