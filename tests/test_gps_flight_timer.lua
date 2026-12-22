-- The flight timer: a flight taken on the flight map is timed hop by hop as
-- the planner prices it, counts down from the takeoff, sets its clock afresh
-- at each master passed, lives through a reload, and shows in the arrow's
-- box or in a box of its own where the arrow's sits.
local H = require("Harness")

local CURRENT, REACHABLE = 0, 1
local LIST = {
    { nodeID = 10, slotIndex = 1, state = CURRENT, name = "Here" },
    { nodeID = 11, slotIndex = 2, state = REACHABLE, name = "Midway" },
    { nodeID = 12, slotIndex = 3, state = REACHABLE, name = "Far Town" },
}
local ROUTES = { [3] = { 2, 3 }, [2] = { 2 } }

local function Load(opts)
    local f = assert(io.open(H.Path("Flights.lua"), "rb"))
    local src = f:read("*a"):gsub("\r\n", "\n")
    f:close()
    local clock = opts.clock or { now = 1000 }
    local state = { onTaxi = opts.onTaxi or false, hooks = {}, frames = {} }
    local db = opts.db or {}
    local L = { GPS_FLIGHT_LANDING_FMT = "Landing in %s" }
    local ns = {
        L = L, Utils = { RegisterEventIfValid = function() end },
        GPSData = {
            nodes = { [10] = { ci = 1, wx = 0, wy = 0 }, [11] = { ci = 1, wx = 3200, wy = 0 },
                      [12] = { ci = 1, wx = 3200, wy = 6400 } },
            legs = { { 10, 11, 3200 }, { 11, 12, 6400, 95 } },
            speeds = { taxi = 32 },
        },
        GPSArrow = opts.arrow, GPSWorldPin = opts.pin,
    }
    local function Frame()
        local fr = { scripts = {} }
        function fr:SetScript(k, fn) self.scripts[k] = fn end
        function fr:GetScript(k) return self.scripts[k] end
        return setmetatable(fr, { __index = function() return function() end end })
    end
    local env = setmetatable({
        EasyFind = { db = db, _ns = ns },
        CreateFrame = function()
            local fr = Frame()
            state.frames[#state.frames + 1] = fr
            return fr
        end,
        UIParent = Frame(),
        hooksecurefunc = function(name, fn) state.hooks[name] = fn end,
        TakeTaxiNode = function() end,
        GetTime = function() return clock.now end,
        time = function() return math.floor(clock.now) end,
        C_Timer = { After = function(_, fn) fn() end, NewTicker = function() return { Cancel = function() end } end },
        UnitOnTaxi = function() return state.onTaxi end,
        C_Map = { GetBestMapForUnit = function() return nil end },
        GetTaxiMapID = function() return 1415 end,
        C_TaxiMap = { GetAllTaxiNodes = function() return LIST end },
        Enum = { FlightPathState = { Current = CURRENT, Reachable = REACHABLE } },
        GetNumRoutes = function(slot) return #(ROUTES[slot] or {}) end,
        TaxiGetNodeSlot = function(slot, hop, isSource)
            if isSource then return hop == 1 and 1 or ROUTES[slot][hop - 1] end
            return ROUTES[slot][hop]
        end,
    }, { __index = _G })
    env._G = env
    assert(load(src, "=Flights.lua", "t", env))("EasyFind_GPS", {})
    local Flights = ns.GPSFlights
    local function Fire(event)
        for _, fr in ipairs(state.frames) do
            local fn = fr.scripts.OnEvent
            if fn then fn(fr, event) end
        end
    end
    return Flights, Flights._Timer, { clock = clock, state = state, db = db, Fire = Fire, ns = ns }
end

local tests = {}

function tests.aFlightTaken_isTimedHopByHop_asThePlannerPricesIt()
    local _, Timer, t = Load({ db = { gpsFlown = { ["10>11"] = { 80 } } } })
    t.state.hooks.TakeTaxiNode(3)
    local trip = Timer.trip
    H.assertNotNil(trip, "a trip for the slot")
    H.assertEq(trip.name, "Far Town")
    H.assertEq(#trip.legs, 2, "through Midway")
    H.assertEq(trip.legs[1].sec, 80, "flown on this account")
    H.assertEq(trip.legs[2].sec, 95, "the data's own time")
    H.assertEq(trip.total, 175)
    _, Timer, t = Load({})
    t.state.hooks.TakeTaxiNode(2)
    H.assertEq(Timer.trip.legs[1].sec, 100, "unflown, no time in the data: its length at the flight speed")
end

function tests.itCountsDownFromTheTakeoff_andAfreshAtEachMasterPassed()
    local Flights, Timer, t = Load({})
    t.state.hooks.TakeTaxiNode(3)
    t.clock.now = t.clock.now + 2
    t.state.onTaxi = true
    t.Fire("PLAYER_CONTROL_LOST")
    H.assertEq(Flights.Remaining(), 195)
    t.clock.now = t.clock.now + 50
    H.assertEq(Flights.Remaining(), 145)
    H.assertEq(Flights.LandingLine(), "Landing in 2:25")
    t.clock.now = t.clock.now + 40
    Timer.Passed(11)
    H.assertEq(Flights.Remaining(), 95, "Midway passed: only the last hop is left")
    t.clock.now = t.clock.now + 200
    H.assertEq(Flights.Remaining(), 0, "never below nothing")
    t.state.onTaxi = false
    t.Fire("PLAYER_CONTROL_GAINED")
    H.assertNil(Flights.Remaining(), "landed: no timer")
    H.assertNil(t.db.gpsFlightNow, "nor a saved one")
end

function tests.aFlightTakenLongBefore_isNotTheOneUnderWay()
    local Flights, _, t = Load({})
    t.state.hooks.TakeTaxiNode(3)
    t.clock.now = t.clock.now + 61
    t.state.onTaxi = true
    t.Fire("PLAYER_CONTROL_LOST")
    H.assertNil(Flights.Remaining())
end

function tests.switchedOff_noLine()
    local Flights, _, t = Load({ db = { gpsFlightTimer = false } })
    t.state.hooks.TakeTaxiNode(3)
    t.state.onTaxi = true
    t.Fire("PLAYER_CONTROL_LOST")
    H.assertNotNil(Flights.Remaining(), "still timed, for the trip's own estimate")
    H.assertNil(Flights.LandingLine())
end

function tests.theClock_readsMinutesAndSeconds_hoursPastOne()
    local Flights = Load({})
    H.assertEq(Flights.Clock(65), "1:05")
    H.assertEq(Flights.Clock(59.6), "1:00")
    H.assertEq(Flights.Clock(3725), "1:02:05")
end

function tests.aReloadMidFlight_keepsTheLanding()
    local db = {}
    local Flights, _, t = Load({ db = db })
    t.state.hooks.TakeTaxiNode(3)
    t.state.onTaxi = true
    t.Fire("PLAYER_CONTROL_LOST")
    t.clock.now = t.clock.now + 30
    Flights._Timer.Passed(10)
    H.assertNotNil(db.gpsFlightNow, "saved")
    local Again, _, t2 = Load({ db = db, clock = t.clock, onTaxi = true })
    t2.Fire("PLAYER_ENTERING_WORLD")
    H.assertEq(Again.Remaining(), 195, "the same landing after the reload")
    local Landed, _, t3 = Load({ db = db, clock = t.clock, onTaxi = false })
    t3.Fire("PLAYER_ENTERING_WORLD")
    H.assertNil(Landed.Remaining())
    H.assertNil(db.gpsFlightNow, "landed meanwhile: let go")
end

function tests.theBox_standsInForTheArrowsWhileThatIsAway()
    local shows, placed = false, nil
    local filled = {}
    local box = { shown = false }
    function box:Show() self.shown = true end
    function box:Hide() self.shown = false end
    function box:EnableMouse() end
    function box:SetFrameStrata() end
    local arrow = { ShowsPlate = function() return shows end, PlaceBox = function(b) placed = b end }
    local pin = { NewPlate = function() return box end,
                  FillPlate = function(_, text, sub) filled.text, filled.sub = text, sub end }
    local _, Timer, t = Load({ arrow = arrow, pin = pin })
    t.state.hooks.TakeTaxiNode(3)
    t.state.onTaxi = true
    t.Fire("PLAYER_CONTROL_LOST")
    H.assertTrue(box.shown, "no arrow box: its own")
    H.assertTrue(placed == box, "where the arrow's sits")
    H.assertEq(filled.text, "Far Town")
    H.assertEq(filled.sub, "Landing in 3:15")
    shows = true
    Timer.Tick()
    H.assertFalse(box.shown, "the arrow's box carries it instead")
end

function tests.theArrowsBox_carriesTheCountdown()
    local src = assert(io.open(H.Path("WorldPin.lua"), "rb")):read("*a")
    local lines = src:sub((assert(src:find("function WorldPin.PlateLines", 1, true))))
    H.assertNotNil(lines:find("local landing = ns.GPSFlights and ns.GPSFlights.LandingLine()", 1, true))
    local gps = assert(io.open(H.Path("GPS.lua"), "rb")):read("*a")
    H.assertNotNil(gps:find("(ns.GPSFlights and ns.GPSFlights.Remaining()) or Engine:TravelSeconds", 1, true),
        "the trip's time on a flight is the timer's")
end

local pass, fail, failures = H.runSuite("GPSFlightTimer", tests)
return { pass = pass, fail = fail, failures = failures }
