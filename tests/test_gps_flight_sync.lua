-- A classic client tells a character's flight points only at a flight
-- master's map, so before one is opened on a continent the route walks
-- there. When a plan with every flight point learned would fly and arrive
-- sooner, a line under the route says to open one (players' comments,
-- 2026-12-10: "it doesnt pick a flight path whenever I make a journey").
local H = require("Harness")

local function Source()
    local f = assert(io.open(H.Path("GPS.lua"), "rb"))
    local src = f:read("*a"):gsub("\r\n", "\n")
    f:close()
    return src
end

local function Cut(src, from, to)
    local s = assert(src:find(from, 1, true), from)
    local _, e = src:find(to, s, true)
    return src:sub(s, assert(e, to))
end

-- Walking 600 s; with every flight point learned, opts.flying s, flying
-- from node 1 (Kalimdor) unless opts.flyFrom says another.
local function Load(opts)
    local src = Source()
    local db = opts.db or {}
    local GPS = { Avoids = function() return {} end, AnySurfaceVisible = function() return true end,
                  HasDungeonTeleports = function() return false end,
                  ContinentName = function(ci) return ({ [0] = "Eastern Kingdoms", [1] = "Kalimdor" })[ci] end,
                  StepNear = function() return nil end }
    function GPS:BuildStops(_, _, avoid)
        if avoid and avoid.unlearned == false then
            return { { kind = "travel" }, { kind = "taxi", nodeID = opts.flyFrom or 1 }, { kind = "travel" } }, opts.flying
        end
        return { { kind = "travel" } }, 600
    end
    local env = setmetatable({
        GPS = GPS, DB = function() return db end, sformat = string.format,
        EtaText = function(s) return tostring(s) end,
        ns = { GPSJumps = { Any = function() return false end },
               GPSRoute = { AVOID_KIND = { taxi = "taxi" }, recordedKnown = opts.recorded },
               GPSData = { classic = opts.classic ~= false, abilities = {},
                           nodes = { [1] = { ci = 1 }, [2] = { ci = 1 }, [3] = { ci = 0 } } } },
        L = setmetatable({}, { __index = function(_, k) return k .. "(%s)" end }),
    }, { __index = _G })
    local chunk = Cut(src, "local OTHER_WAYS = 2", "\n    return \"walk\"\nend\n")
        .. Cut(src, "function GPS.FirstFlightContinent(steps)", "\n    return nil\nend\n")
        .. Cut(src, "function GPS.FlightsRecordedOn(ci)", "\n    return false\nend\n")
        .. Cut(src, "local function OtherWays(route)", "\n    return ways\nend\n")
        .. Cut(src, "function GPS.UsesHearth(steps)", "\n    return nil\nend\n")
        .. Cut(src, "local function AdviceLines(route)", "\n    return #out > 0 and out or nil\nend\n")
        .. "\nreturn OtherWays, AdviceLines"
    local OtherWays, AdviceLines = assert(load(chunk, "=GPS.lua flight sync", "t", env))()
    local route = { dest = {}, steps = opts.steps or { { kind = "travel" } }, total = 600,
                    flightSyncSeen = opts.seen, advice = opts.advice }
    route.others = OtherWays(route)
    return route, AdviceLines
end

local function SyncLine(route, AdviceLines)
    for _, line in ipairs(AdviceLines(route) or {}) do
        if line.sync then return line end
    end
    return nil
end

local tests = {}

function tests.noFlightPointsOnRecord_theLineSaysToOpenAMap()
    local line = SyncLine(Load({ flying = 300 }))
    H.assertNotNil(line, "a line under the route")
    H.assertEq(line.text, "GPS_FLIGHT_SYNC_FMT(Kalimdor)", "naming the continent the flight would leave from")
    H.assertNil(line.other, "a click takes no flight the character may not have")
    H.assertEq(line.dismiss, "flightSyncSeen", "put away with its X")
end

function tests.aFlightPointOnRecordThere_noLine()
    H.assertNil(SyncLine(Load({ flying = 300, recorded = { [2] = true } })),
        "a map opened there: what is missing is not learned")
end

function tests.onRecordOnlyOnAnotherContinent_theLineStays()
    H.assertNotNil(SyncLine(Load({ flying = 300, recorded = { [3] = true } })))
end

function tests.flyingNotQuicker_noLine()
    H.assertNil(SyncLine(Load({ flying = 700 })))
end

function tests.aRouteThatFlies_noLine()
    H.assertNil(SyncLine(Load({ flying = 300, steps = { { kind = "taxi", nodeID = 1 } } })))
end

function tests.retailKnowsFlightsFromItsMap_noLine()
    H.assertNil(SyncLine(Load({ flying = 300, classic = false })))
end

function tests.putAway_noLine()
    H.assertNil(SyncLine(Load({ flying = 300, seen = true })))
end

function tests.otherWaysAndHearthstoneOff_theLineStillShows()
    H.assertNotNil(SyncLine(Load({ flying = 300, db = { gpsShowOtherWays = false, gpsHearthTip = false } })))
end

function tests.theWarningLeads_aboveTheSteps()
    local route, AdviceLines = Load({ flying = 300, advice = { pickups = { { id = 18, name = "Booty Bay", p = {} } } } })
    local lines = AdviceLines(route)
    local src = Source()
    local env = setmetatable({ GPS = {} }, { __index = _G })
    local chunk = Cut(src, "local function TipsAfter(tips, i, n)", "\n    return out\nend\n")
        .. Cut(src, "function GPS.TipsLead(tips)", "\n    return out\nend\n") .. "\nreturn TipsAfter"
    local TipsAfter = assert(load(chunk, "=GPS.lua tips", "t", env))()
    local lead, last = env.GPS.TipsLead(lines), TipsAfter(lines, nil, 1)
    H.assertEq(#lead, 1, "one line drawn above the steps")
    H.assertTrue(lead[1].sync == true, "the warning")
    for _, line in ipairs(last) do H.assertNil(line.sync, "and not again after them") end
    H.assertTrue(src:find("if tips then PlaceTips(GPS.TipsLead(tips)) end\n    for i = first, only or shown do", 1, true) ~= nil,
        "the lead lines are placed before the first step")
end

-- Above the steps no step's text stands beside it: the warning starts and
-- ends where the danger line does; the same row under a step is set in.
function tests.theWarning_linesUpWithTheDangerLine()
    local env = setmetatable({ GPS = { NumberInset = function() return 5 end }, mmax = math.max }, { __index = _G })
    assert(load(Cut(Source(), "function GPS.PlaceTipText(", "\n    return mmax(40, inset and listW - 30 - inset or listW - 36 - room)\nend\n"),
        "=GPS.lua tip text", "t", env))()
    local function Part()
        return { ClearAllPoints = function(self) self.at = nil end, SetPoint = function(self, ...) self.at = { ... } end }
    end
    local row = { tip = { lead = true }, text = Part(), close = Part() }
    H.assertEq(env.GPS.PlaceTipText(row, {}, nil, 300, 14), 265, "the danger line's width")
    H.assertEq(row.text.at[4], 11, "the danger line's left edge")
    H.assertEq(row.close.at[1], "TOPRIGHT", "its X at the danger line's")
    H.assertEq(row.close.at[4], -8, "its X at the danger line's")
    row.tip = {}
    H.assertEq(env.GPS.PlaceTipText(row, {}, nil, 300, 14), 250, "under a step, as before")
    H.assertEq(row.text.at[4], 30, "with the step's text")
    H.assertEq(row.close.at[2], row.text, "its X after the text")
end

-- Opening a flight master's map: the route is planned again when the map
-- shows points the planner did not have (a new player's first map, or a
-- record set aside by /efd gpsfresh); not when nothing is new.
local function OpenMap(saved, used)
    local w = { planned = 0, took = 0 }
    local route = { dest = {}, steps = { { kind = "travel" } }, active = 1, others = { { way = "flightsync", ci = 0 } } }
    local c = { flights = saved, route = route }
    local engine = { recordedKnown = used == "saved" and saved or used, ForgetKnown = function() end }
    local GPS = { TakeRouteFlight = function() w.took = w.took + 1 end, ViaLeft = function() return nil end }
    function GPS:Plan(_, _, done)
        w.planned = w.planned + 1
        done({ { kind = "taxi", nodeID = 18, toID = 20 } }, 120, nil)
    end
    function GPS.Replanned(r, steps) r.steps = steps end
    local env = setmetatable({
        GPS = GPS, CharDB = function() return c end, GetTaxiMapID = function() return 1415 end,
        C_TaxiMap = { GetAllTaxiNodes = function() return { { nodeID = 18, state = 0 }, { nodeID = 20, state = 1 } } end },
        Enum = { FlightPathState = { Current = 0, Reachable = 1, Unreachable = 2 } },
        ns = { GPSRoute = engine }, Route = function() return route end,
        TrackStep = function() end,
        AfterRoute = function(onlyDraw) w.after = onlyDraw == nil and "plan other ways" or "draw only" end,
    }, { __index = _G })
    local chunk = Cut(Source(), "local function RecordKnownFlights()", "\n        TrackStep(1)\n    end)\nend\n")
        .. "\nreturn RecordKnownFlights"
    assert(load(chunk, "=GPS.lua RecordKnownFlights", "t", env))()()
    return w, engine, c
end

function tests.aFlightMap_replansWhenItShowsPointsThePlannerLacked()
    local w, engine, c = OpenMap({ [18] = true, [20] = true }, {})
    H.assertEq(w.planned, 1, "set aside: planned again")
    H.assertNil(c.route.others, "the other ways worked out for the walk are dropped")
    H.assertEq(w.after, "plan other ways", "and worked out again for the new steps")
    H.assertTrue(engine.recordedKnown == c.flights, "the saved record is the planner's again")
    H.assertEq(OpenMap({}, "saved").planned, 1, "a new player's first map: planned again")
    local same = OpenMap({ [18] = true, [20] = true }, "saved")
    H.assertEq(same.planned, 0, "nothing new: the route stays")
    H.assertEq(same.took, 1, "and takes its flight as before")
end

-- Lines worked out before a replan: the warning checks its own conditions as drawn.
function tests.aWarningOlderThanTheRoute_isNotDrawn()
    local route, AdviceLines = Load({ flying = 300 })
    route.steps = { { kind = "taxi", nodeID = 1 }, { kind = "travel" } }
    H.assertNil(SyncLine(route, AdviceLines), "the route flies now")
    local record = {}
    local walking, Lines = Load({ flying = 300, recorded = record })
    H.assertNotNil(SyncLine(walking, Lines), "still walking, nothing on record: shown")
    record[2] = true
    H.assertNil(SyncLine(walking, Lines), "a map opened in Kalimdor since: gone")
end

function tests.thePlanWithEveryFlightLearned_isAskedOfThePlanner()
    local src = Source()
    H.assertTrue(src:find("if avoid and avoid.unlearned == false then opts.known = false end", 1, true) ~= nil,
        "BuildRoute turns the avoid key into the planner's every-point-known option")
end

local pass, fail, failures = H.runSuite("GPSFlightSync", tests)
return { pass = pass, fail = fail, failures = failures }
