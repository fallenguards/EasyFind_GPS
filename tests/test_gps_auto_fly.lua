-- Take flights automatically (GPS.lua TakeRouteFlight; a player's ask,
-- 2026-11-30: "option to auto-engage flight paths"): off unless picked.
-- On, the route's next flight is taken when the flight map opens at its
-- flight master and offers where it lands; a map of another master, a
-- landing not offered, or a route with no flight ahead takes nothing.
local H = require("Harness")

local function Source()
    local f = assert(io.open(H.Path("GPS.lua"), "rb"))
    local src = f:read("*a"):gsub("\r\n", "\n")
    f:close()
    return src
end

local function Slice(src, head)
    local s = assert(src:find(head, 1, true), head .. " not in GPS.lua")
    local _, e = src:find("\nend\n", s)
    return src:sub(s, e)
end

local STATE = { Current = 0, Reachable = 1, Unreachable = 2 }

-- Orgrimmar's master (23) open: Crossroads (25) and Thunder Bluff (22)
-- offered, Gadgetzan (40) not learned.
local function Map()
    return {
        { nodeID = 23, slotIndex = 1, state = STATE.Current },
        { nodeID = 25, slotIndex = 2, state = STATE.Reachable },
        { nodeID = 22, slotIndex = 3, state = STATE.Reachable },
        { nodeID = 40, slotIndex = 4, state = STATE.Unreachable },
    }
end

local function World(db)
    local w = { taken = {} }
    local env = setmetatable({
        GPS = {}, DB = function() return db end,
        Enum = { FlightPathState = STATE },
        TakeTaxiNode = function(slot) w.taken[#w.taken + 1] = slot end,
    }, { __index = _G })
    assert(load(Slice(Source(), "function GPS.NextRide(route)"), "=GPS.lua NextRide", "t", env))()
    assert(load(Slice(Source(), "function GPS.TakeRouteFlight(route, list)"), "=GPS.lua TakeRouteFlight", "t", env))()
    w.Take = env.GPS.TakeRouteFlight
    return w
end

local function Route(from, to, active)
    return { active = active or 1, steps = {
        { kind = "walk" }, { kind = "taxi", nodeID = from, toID = to }, { kind = "walk" },
    } }
end

local tests = {}

function tests.offUnlessPicked()
    local w = World({})
    H.assertFalse(w.Take(Route(23, 25, 2), Map()))
    H.assertEq(#w.taken, 0)
    local src = Source()
    H.assertTrue(src:find('Check("autoFly", L["GPS_AUTO_FLY"], L["GPS_AUTO_FLY_TT"],\n            function() local d = DB() return d ~= nil and d.gpsAutoFly == true end', 1, true) ~= nil,
        "a switch reading off unless set")
    H.assertTrue(src:find('"arriveAnyFloor", "autoFly", "gpsBoatAlert" }) do', 1, true) ~= nil, "placed on the page")
end

function tests.on_theRoutesFlightIsTaken_atItsMaster()
    local w = World({ gpsAutoFly = true })
    H.assertTrue(w.Take(Route(23, 22, 2), Map()))
    H.assertEq(w.taken[1], 3, "the slot of where it lands")
    H.assertEq(#w.taken, 1)
end

-- The walk to the master may not be marked done yet when the map opens.
function tests.theFlightAhead_countsFromTheStepBefore()
    local w = World({ gpsAutoFly = true })
    H.assertTrue(w.Take(Route(23, 25, 1), Map()))
    H.assertEq(w.taken[1], 2)
end

function tests.anotherMastersMap_orALandingNotOffered_takesNothing()
    local w = World({ gpsAutoFly = true })
    H.assertFalse(w.Take(Route(25, 22, 2), Map()), "the route flies from the Crossroads, this is Orgrimmar")
    H.assertFalse(w.Take(Route(23, 40, 2), Map()), "Gadgetzan is not offered")
    H.assertFalse(w.Take({ active = 1, steps = { { kind = "walk" } } }, Map()), "no flight on the route")
    H.assertEq(#w.taken, 0)
end

-- Only the next flight: a later one from this same master is not it.
function tests.onlyTheNextFlight()
    local w = World({ gpsAutoFly = true })
    local route = { active = 1, steps = {
        { kind = "taxi", nodeID = 25, toID = 23 }, { kind = "walk" }, { kind = "taxi", nodeID = 23, toID = 22 },
    } }
    H.assertFalse(w.Take(route, Map()))
    H.assertEq(#w.taken, 0)
end

-- A master whose answer changes the plan plans again first: no flight is
-- taken on the old plan.
function tests.aPlanMadeAgain_takesNoFlight()
    local record = Slice(Source(), "local function RecordKnownFlights()")
    H.assertTrue(record:find("if not stale then\n        if GPS.TakeRouteFlight(route, list) then return true end", 1, true) ~= nil)
end

-- A master who talks first ("I need a ride", The Sepulcher's on Forever):
-- the ride is picked when the route's next flight sets out from this master
-- and the player stands at it, so the flight map opens; Shift talks as usual.
local SEPULCHER = { ci = 0, wx = 500, wy = 1500 }

local function Ride(opts)
    local w = { picked = {} }
    local env = setmetatable({
        GPS = { TAXI_GOSSIP_ICON = 132057, RIDE_NEAR = 40 },
        DB = function() return opts.db end,
        Route = function() return opts.route end,
        PlayerWorldPos = function() return opts.at.ci, opts.at.wx, opts.at.wy end,
        IsShiftKeyDown = function() return opts.shift == true end,
        ns = { GPSData = { nodes = { [10] = SEPULCHER } } },
        C_GossipInfo = {
            GetOptions = function() return opts.options end,
            SelectOption = function(id) w.picked[#w.picked + 1] = id end,
        },
    }, { __index = _G })
    assert(load(Slice(Source(), "function GPS.NextRide(route)"), "=GPS.lua NextRide", "t", env))()
    assert(load(Slice(Source(), "function GPS.TakeRouteRide()"), "=GPS.lua TakeRouteRide", "t", env))()
    w.result = env.GPS.TakeRouteRide()
    return w
end

local RIDE = { { icon = 132058, gossipOptionID = 7, name = "Train me." }, { icon = 132057, gossipOptionID = 55, name = "I need a ride." } }

local function RideOpts(over)
    local o = { db = { gpsAutoFly = true }, at = { ci = 0, wx = 510, wy = 1500 }, options = RIDE,
                route = { active = 1, steps = { { kind = "walk" }, { kind = "taxi", nodeID = 10, toID = 11 } } } }
    for k, v in pairs(over or {}) do o[k] = v end
    return o
end

function tests.aMasterWhoTalksFirst_givesTheRide()
    local w = Ride(RideOpts())
    H.assertTrue(w.result)
    H.assertEq(table.concat(w.picked, ","), "55", "the ride, not the trainer's line")
end

function tests.theRide_onlyWhenItIsTheRoutesFlight()
    H.assertEq(#Ride(RideOpts({ db = {} })).picked, 0, "the setting off")
    H.assertEq(#Ride(RideOpts({ shift = true })).picked, 0, "Shift talks as usual")
    H.assertEq(#Ride(RideOpts({ at = { ci = 0, wx = 700, wy = 1500 } })).picked, 0, "another master, 200 yd off")
    H.assertEq(#Ride(RideOpts({ options = { RIDE[1] } })).picked, 0, "no ride offered")
    local done = { active = 3, steps = { { kind = "walk" }, { kind = "taxi", nodeID = 10, toID = 11 }, { kind = "walk" } } }
    H.assertEq(#Ride(RideOpts({ route = done })).picked, 0, "the flight is behind")
end

-- A guide's stop comes first (Thousand Needles, 2026-12-02: step 1 "Loot the
-- Incendia Agave Plants", the flight from Freewind Post to Thunder Bluff
-- step 5): a talk with Freewind's master flew the player off before the
-- loot. A flight is taken only when no trip or guide stop lies before it.
function tests.aStopBeforeTheFlight_takesNoFlight()
    local loot = { name = "Incendia Agave", hold = true }
    local route = { active = 1, steps = {
        { kind = "travel", tripStop = loot }, { kind = "travel" }, { kind = "lift" }, { kind = "travel" },
        { kind = "taxi", nodeID = 10, toID = 11 }, { kind = "travel", tripStop = { name = "Innkeeper Pala" } },
    } }
    H.assertEq(#Ride(RideOpts({ route = route })).picked, 0, "no ride asked for")
    local w = World({ gpsAutoFly = true })
    local flight = { active = 1, steps = {
        { kind = "travel", tripStop = loot }, { kind = "travel" }, { kind = "taxi", nodeID = 23, toID = 22 },
    } }
    H.assertFalse(w.Take(flight, Map()), "the flight map open: no flight taken")
    H.assertEq(#w.taken, 0)
    flight.active = 2
    H.assertTrue(w.Take(flight, Map()), "the stop done: the flight is next")
    H.assertEq(w.taken[1], 3)
    route.active = 2
    H.assertEq(table.concat(Ride(RideOpts({ route = route })).picked, ","), "55", "and the ride")
end

function tests.theRide_isHeardWhenAMasterTalks()
    local src = Source()
    H.assertTrue(src:find('loginFrame:RegisterEvent("GOSSIP_SHOW")', 1, true) ~= nil)
    H.assertTrue(src:find('if event == "GOSSIP_SHOW" then\n        GPS.TakeRouteRide()', 1, true) ~= nil)
end

-- Its label has room for about 28 Latin letters beside its switch (a CJK
-- or Hangul character two); five languages' first wording ran past it.
function tests.itsLabel_fitsItsRow_inEveryLanguage()
    for _, locale in ipairs({ "enUS", "deDE", "esES", "esMX", "frFR", "itIT", "koKR", "ptBR", "ruRU", "zhCN", "zhTW" }) do
        local f = assert(io.open(H.Path("Locales/" .. locale .. ".lua"), "rb"))
        local text = f:read("*a"):gsub("\r\n", "\n")
        f:close()
        for _, key in ipairs({ "GPS_AUTO_FLY", "GPS_BOX_LINES" }) do
            local label = assert(text:match('L%["' .. key .. '"%]%s*= "(.-)"\n'), locale .. " " .. key)
            local w = 0
            for _, code in utf8.codes(label) do
                w = w + ((code >= 0x1100 and code <= 0x11FF or code >= 0x2E80) and 2 or 1)
            end
            H.assertTrue(w <= 28, locale .. " " .. key .. " is " .. w .. " wide: " .. label)
        end
    end
end

local pass, fail, failures = H.runSuite("GPSAutoFly", tests)
return { pass = pass, fail = fail, failures = failures }
