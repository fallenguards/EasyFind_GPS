-- A route's other ways (the hearthstone's line among them) are owed to it
-- until they land: a planner busy at their turn dropped them for good, and
-- after a reload no line ever showed (2026-12-08, Mulgore to Undercity: 1056 s
-- as planned, 619 s by the hearthstone, "why is this not offering to use my
-- hearthstone?").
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

-- A planner of one job at a time; a new plan takes the running one's place.
local function Load()
    local queue, route = {}, { dest = { name = "An Unholy Alliance" }, steps = {} }
    local planner = { job = nil }
    local GPS = { AnySurfaceVisible = function() return true end }
    function GPS:IsPlanning() return planner.job ~= nil end
    function GPS:Plan(_, build, done) planner.job = { build = build, done = done } end
    function GPS:BuildStops() return nil, nil, { pickups = {} } end
    function GPS.SettleGrid() end
    local env = setmetatable({
        GPS = GPS, ns = {},
        Route = function() return route end,
        Utils = { SafeAfter = function(_, fn) queue[#queue + 1] = fn end },
        OtherWays = function() return { { way = "hearth", name = "Hearthstone", total = 619 } } end,
    }, { __index = _G })
    local chunk = Cut(Source(), "local jobsPending = 0", "\n        PlanOtherWays()\n    end\nend\n")
        .. "\nreturn PlanOtherWays"
    local PlanOtherWays = assert(load(chunk, "=GPS.lua other ways", "t", env))()
    local function Frame()
        local due = queue
        queue = {}
        for _, fn in ipairs(due) do fn() end
    end
    -- The running job ends: its result, then the retry, as PlanStep does.
    local function Finish()
        local job = planner.job
        planner.job = nil
        job.done(job.build())
        GPS.RetryOtherWays()
    end
    return route, PlanOtherWays, Frame, Finish, GPS
end

local tests = {}

function tests.plannerBusyAtTheirTurn_theyLandOnceItIsFree()
    local route, PlanOtherWays, Frame, Finish, GPS = Load()
    GPS:Plan(nil, function() return true end, function() end)   -- the follower's walk
    PlanOtherWays()
    Frame()
    H.assertNil(route.others, "put off while the walk runs")
    H.assertTrue(route.othersOwed, "still owed")
    Finish()                                                      -- the walk ends
    Frame()
    Finish()                                                      -- the other ways' plan
    H.assertEq(route.others and route.others[1].way, "hearth", "the hearthstone's line")
    H.assertNil(route.othersOwed)
end

function tests.theirPlanReplaced_askedAgain()
    local route, PlanOtherWays, Frame, Finish, GPS = Load()
    PlanOtherWays()
    Frame()
    GPS:Plan(nil, function() return true end, function() end)   -- takes its place
    Finish()
    H.assertNil(route.others)
    Frame()
    Finish()
    H.assertEq(route.others and route.others[1].way, "hearth")
end

function tests.landed_notAskedAgain()
    local route, PlanOtherWays, Frame, Finish, GPS = Load()
    PlanOtherWays()
    Frame()
    Finish()
    H.assertNotNil(route.others)
    GPS:Plan(nil, function() return true end, function() end)
    Finish()
    Frame()
    H.assertFalse(GPS:IsPlanning(), "nothing more planned")
end

-- Every plan's end asks; a route shown afresh owes them before its walks.
function tests.thePlannerAndTheRouteAsk()
    local src = Source()
    H.assertTrue(Cut(src, "local function PlanStep()", "\nend\n"):find("GPS.RetryOtherWays()", 1, true) ~= nil)
    H.assertTrue(Cut(src, "local function AfterRoute(onlyDraw)", "Soon(function()")
        :find("if shownRoute and not onlyDraw then shownRoute.othersOwed = true end", 1, true) ~= nil)
end

local pass, fail, failures = H.runSuite("GpsOtherWaysOwed", tests)
return { pass = pass, fail = fail, failures = failures }
