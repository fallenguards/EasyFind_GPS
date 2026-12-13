-- Dangerous areas in three levels (2026-12-07, asked for on
-- 2026-11-30: "maybe we need danger level flyout ... one that always sticks
-- to roads when possible unless there's a significantly quicker route"):
-- Off / Creatures above my level / Keep to the roads, over the two avoid
-- keys the planner reads, and a line offering the way through the creatures
-- when it saves time ("You can cut through some mobs to save x time").
local H = require("Harness")

local function Source()
    local f = assert(io.open(H.Path("GPS.lua"), "rb"))
    local src = f:read("*a"):gsub("\r\n", "\n")
    f:close()
    return src
end

local function Cut(src, from, to)
    local s = assert(src:find(from, 1, true), from)
    local e = assert(src:find(to, s, true), to)
    return src:sub(s, e - 1)
end

local function Avoid(db, opts)
    opts = opts or {}
    local GPS, replans = {}, 0
    local route = opts.route
    local env = setmetatable({
        GPS = GPS, L = setmetatable({}, { __index = function(_, k) return k end }), DB = function() return db end,
        ns = { GPSRoute = { HasTeleports = function() return false end },
               NPC_DATA = opts.creatures ~= false and { danger = true } or nil,
               GPSNav = { HasRoads = function() return opts.roads ~= false end } },
        Route = function() return route end,
    }, { __index = _G })
    GPS.PlanAgain = function() replans = replans + 1 end
    local src = Source()
    local chunk = Cut(src, "function GPS.Avoids()", "\n-- This character's slot")
        .. Cut(src, "function GPS.AvoidKinds()", "\n-- The menu row hiding the steps already done")
    assert(load(chunk, "=GPS.lua danger levels", "t", env))()
    return GPS, function() return replans end
end

local function Has(list, kind)
    for i = 1, #list do if list[i] == kind then return true end end
    return false
end

local tests = {}

function tests.threeLevels_savedAsTheTwoKeysThePlannerReads()
    local db = {}
    local GPS, replans = Avoid(db)
    H.assertEq(GPS.DangerLevel(), "above", "around creatures above the level by default")
    GPS.SetDangerLevel("roads")
    H.assertEq(GPS.DangerLevel(), "roads")
    H.assertTrue(db.gpsAvoid.offroad == true and db.gpsAvoid.danger == nil, "roads, creatures still gone around")
    GPS.SetDangerLevel("off")
    H.assertEq(GPS.DangerLevel(), "off")
    H.assertTrue(db.gpsAvoid.danger == false and db.gpsAvoid.offroad == nil, "straight through")
    GPS.SetDangerLevel("above")
    H.assertTrue(db.gpsAvoid.danger == nil and db.gpsAvoid.offroad == nil, "the default saves nothing")
    H.assertEq(replans(), 3, "each pick plans the route again")
end

function tests.aSaveFromBefore_readsAsItsLevel()
    H.assertEq(Avoid({ gpsAvoid = { offroad = true } }).DangerLevel(), "roads", "Ground off the roads on")
    H.assertEq(Avoid({ gpsAvoid = { danger = false } }).DangerLevel(), "off")
    H.assertEq(Avoid({ gpsAvoid = { danger = false, offroad = true } }).DangerLevel(), "roads")
end

function tests.aRoutesOwnSet_takesThePickToo()
    local route = { wayAvoid = { taxi = true } }
    local GPS = Avoid({}, { route = route })
    GPS.SetDangerLevel("roads")
    H.assertTrue(route.wayAvoid.offroad == true and route.wayAvoid.taxi == true)
end

function tests.theRoadsLevel_onlyWhereTheGridHasRoads()
    local GPS = Avoid({ gpsAvoid = { offroad = true } }, { roads = false })
    local values = {}
    for _, level in ipairs(GPS.DangerLevels()) do values[#values + 1] = level[1] end
    H.assertEq(table.concat(values, ","), "off,above")
    H.assertEq(GPS.DangerLevel(), "above", "no roads: the level below")
end

function tests.theRoadsSwitch_foldsIntoTheLevels_whereCreaturesAreKnown()
    local with = Avoid({}).AvoidKinds()
    H.assertTrue(Has(with, "danger"))
    H.assertFalse(Has(with, "offroad"), "one setting")
    local without = Avoid({}, { creatures = false }).AvoidKinds()
    H.assertFalse(Has(without, "danger"))
    H.assertTrue(Has(without, "offroad"), "no creature catalog: the roads keep their own switch")
end

-- The way through: planned with both lifted, offered when it saves 15 s
-- or more, worded as a saving.
local function OtherWays(totals)
    local src = Source()
    local GPS = {}
    local env = setmetatable({
        GPS = GPS, DB = function() return {} end, ns = { GPSRoute = { AVOID_KIND = {} } },
    }, { __index = _G })
    function GPS:BuildStops(_, _, avoid)
        if avoid.danger == false and avoid.offroad == nil then return { {} }, totals.cut end
        return { {} }, totals.shown
    end
    GPS.UsesHearth = function() return nil end
    GPS.HasDungeonTeleports = function() return false end
    GPS.Avoids = function() return nil end
    local chunk = Cut(src, "local OTHER_WAYS = 2", "\n-- The name of the hearthstone") .. "\nreturn OtherWays"
    return assert(load(chunk, "=GPS.lua other ways", "t", env))()
end

function tests.cuttingThroughSaves_offeredAsAWay()
    local ways = OtherWays({ shown = 160, cut = 100 })({ steps = {}, hearthSeen = true })
    local cut
    for _, w in ipairs(ways) do if w.way == "cut" then cut = w end end
    H.assertNotNil(cut, "a minute saved: offered")
    H.assertEq(cut.total, 100)
    H.assertTrue(cut.avoid.danger == false and cut.avoid.offroad == nil, "its way goes through")
    ways = OtherWays({ shown = 160, cut = 150 })({ steps = {}, hearthSeen = true })
    for _, w in ipairs(ways) do H.assertTrue(w.way ~= "cut", "10 s is not worth it") end
    ways = OtherWays({ shown = 160, cut = 100 })({ steps = {}, hearthSeen = true, wayAvoid = { danger = false } })
    for _, w in ipairs(ways) do H.assertTrue(w.way ~= "cut", "already through: nothing to offer") end
end

function tests.theLine_isNamedInEveryLanguage()
    for _, locale in ipairs({ "enUS", "deDE", "esES", "esMX", "frFR", "itIT", "koKR", "ptBR", "ruRU", "zhCN", "zhTW" }) do
        local f = assert(io.open(H.Path("Locales/" .. locale .. ".lua"), "rb"))
        local text = f:read("*a")
        f:close()
        for _, key in ipairs({ "GPS_DANGER_OFF", "GPS_DANGER_ABOVE", "GPS_DANGER_ROADS", "GPS_CUT_THROUGH_FMT" }) do
            H.assertTrue(text:find('L["' .. key .. '"]', 1, true) ~= nil, locale .. " " .. key)
        end
        local cut = text:match('L%["GPS_CUT_THROUGH_FMT"%]%s*=%s*"([^"]*)"')
        H.assertTrue(cut ~= nil and cut:find("%s", 1, true) ~= nil, locale .. ": the saving goes in")
    end
end

-- A transport the player's own Avoid switches leave out: offered when it
-- saves 15 s or more, named as under Avoid, lifted for that route only
-- (flight paths left on for weeks, 2026-12-09).
local function AvoidedWays(totals)
    local src = Source()
    local GPS = {}
    local env = setmetatable({
        GPS = GPS, DB = function() return {} end, ns = { GPSRoute = { AVOID_KIND = { taxi = "taxi" } } },
    }, { __index = _G })
    function GPS:BuildStops(_, _, avoid)
        if avoid.taxi == false then return { { kind = "taxi" } }, totals.flown end
        return { { kind = "travel" } }, totals.shown
    end
    GPS.UsesHearth = function() return nil end
    GPS.HasDungeonTeleports = function() return false end
    GPS.Avoids = function() return nil end
    local chunk = Cut(src, "local OTHER_WAYS = 2", "\n-- The name of the hearthstone") .. "\nreturn OtherWays"
    return assert(load(chunk, "=GPS.lua other ways", "t", env))()
end

function tests.anAvoidedTransport_thatSaves_isOffered()
    local route = { steps = {}, hearthSeen = true, wayAvoid = { taxi = true, danger = false } }
    local found
    for _, w in ipairs(AvoidedWays({ shown = 360, flown = 150 })(route)) do
        if w.way == "avoided" then found = w end
    end
    H.assertNotNil(found, "three and a half minutes saved: offered")
    H.assertEq(found.by, "taxi", "named by the way it takes")
    H.assertTrue(found.avoid.taxi == false and found.avoid.danger == false, "only the transport lifted")
    H.assertTrue(route.wayAvoid.taxi == true, "the route's own set untouched until taken")
    for _, w in ipairs(AvoidedWays({ shown = 360, flown = 350 })(route)) do
        H.assertTrue(w.way ~= "avoided", "10 s is not worth it")
    end
    for _, w in ipairs(AvoidedWays({ shown = 360, flown = 150 })({ steps = {}, hearthSeen = true, wayAvoid = {} })) do
        H.assertTrue(w.way ~= "avoided", "nothing avoided: nothing to offer")
    end
end

function tests.theAvoidedLine_isNamedInEveryLanguage()
    local src = Source()
    H.assertTrue(src:find('L["GPS_AVOIDED_" .. other.by:upper() .. "_FMT"]', 1, true) ~= nil, "a sentence per transport")
    H.assertTrue(src:find('tip.other.way == "avoided" and "GPS_AVOIDED_TT"', 1, true) ~= nil, "its own tooltip")
    for _, locale in ipairs({ "enUS", "deDE", "esES", "esMX", "frFR", "itIT", "koKR", "ptBR", "ruRU", "zhCN", "zhTW" }) do
        local f = assert(io.open(H.Path("Locales/" .. locale .. ".lua"), "rb"))
        local text = f:read("*a")
        f:close()
        for _, kind in ipairs({ "TAXI", "BOAT", "ZEPPELIN", "PORTAL", "TELEPORT" }) do
            local fmt = text:match('L%["GPS_AVOIDED_' .. kind .. '_FMT"%]%s*=%s*"([^"]*)"')
            H.assertTrue(fmt ~= nil and select(2, fmt:gsub("%%s", "")) == 1, locale .. " " .. kind .. ": one %s")
        end
        H.assertTrue(text:find('L["GPS_AVOIDED_TT"]', 1, true) ~= nil, locale .. ": the tooltip")
    end
end

local pass, fail, failures = H.runSuite("GPSDangerLevels", tests)
return { pass = pass, fail = fail, failures = failures }
