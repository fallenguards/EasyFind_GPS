-- A route planned over two hours ago (GPS.lua): a corpse run of hours was
-- dropped at a relog (Forever, 2026-12-04: planned 01:10, logged in 04:23)
-- while its window still listed it, so no arrow showed and the RestedXP
-- extension, told of no route, left its own arrow up. Now it is weighed once
-- the player is in the world: kept while he stands on its way, else cleared
-- as any route is.
local H = require("Harness")

local function Cut(src, from, to)
    local s = assert(src:find(from, 1, true), from .. " not in GPS.lua")
    local e = assert(src:find(to, s, true), to .. " not found")
    return src:sub(s, e - 1)
end

local function Source()
    local f = assert(io.open(H.Path("GPS.lua"), "rb"))
    local src = f:read("*a"):gsub("\r\n", "\n")
    f:close()
    return src
end

local function Load()
    local src = Source()
    local chunk = Cut(src, "local function PointWorld(p)", "-- Whether the player has left the current walk's way")
        .. Cut(src, "function GPS.DropOldRoute()", "\n-- A walk on to another walk")
    local state = { cleared = 0 }
    local GPS = { Clear = function(_, opts) state.cleared, state.opts = state.cleared + 1, opts end }
    local env = setmetatable({
        GPS = GPS, OFF_ROUTE_YARDS = 250, mmax = math.max,
        WorldPos = function(_, x, y) return 0, x * 1000, y * 1000 end,
        Route = function() return state.route end,
        PlayerWorldPos = function() return state.ci, state.px, state.py end,
    }, { __index = _G })
    assert(load(chunk, "=GPS.lua old route", "t", env))()
    return GPS, state
end

-- His route as the save held it: two steps behind him, the corpse walk on.
local function CorpseRun()
    return { t = 0, active = 3, steps = {
        { kind = "travel", go = { ci = 0, wx = 1553, wy = 241 } },
        { kind = "elevator", go = { ci = 0, wx = 1553, wy = 241 }, arrive = { ci = 0, wx = 1534, wy = 241 } },
        { kind = "travel", corpse = true, from = { ci = 0, wx = 1887, wy = 237 }, go = { ci = 0, wx = 1537, wy = 243 } },
        { kind = "travel", go = { ci = 0, wx = 1408, wy = 415 } },
    } }
end

local tests = {}

function tests.anOldRoute_thePlayerOnItsWay_isKept()
    local GPS, state = Load()
    state.route = CorpseRun()
    GPS.oldRoute = state.route
    state.ci, state.px, state.py = 0, 1887, 237
    GPS.DropOldRoute()
    H.assertEq(state.cleared, 0, "the ghost at the graveyard, on its corpse walk: kept")
    H.assertEq(GPS.oldRoute, nil, "weighed once")
end

function tests.anOldRoute_thePlayerElsewhere_isCleared()
    local GPS, state = Load()
    state.route = CorpseRun()
    GPS.oldRoute = state.route
    state.ci, state.px, state.py = 0, 900, -2000
    GPS.DropOldRoute()
    H.assertEq(state.cleared, 1, "far from its way: cleared")
    H.assertTrue(state.opts and state.opts.stay, "the map's page left as it is")
    state.cleared = 0
    GPS.oldRoute = state.route
    state.ci, state.px, state.py = 1, 1887, 237
    GPS.DropOldRoute()
    H.assertEq(state.cleared, 1, "another continent: cleared")
    state.cleared = 0
    GPS.oldRoute = state.route
    state.ci = nil
    GPS.DropOldRoute()
    H.assertEq(state.cleared, 1, "nowhere known: cleared, as before")
end

function tests.aRouteReplacedMeanwhile_isLeftAlone()
    local GPS, state = Load()
    GPS.oldRoute = CorpseRun()
    state.route = CorpseRun()
    state.ci, state.px, state.py = 1, 0, 0
    GPS.DropOldRoute()
    H.assertEq(state.cleared, 0, "a new route since: not the old one's to clear")
end

function tests.login_weighsAnOldRouteInTheWorld_andDropsOnlyAnArrivedOneAtOnce()
    local src = Source()
    local login = assert(src:find("if route and route.arrived then\n        if c then c.route = nil end\n        route = nil\n    end", 1, true),
        "an arrived route dropped")
    local window = assert(src:find("GPS:OpenWindow(true) end", login, true), "before the window opens")
    H.assertTrue(src:find("if (time() - (route.t or 0)) > ROUTE_MAX_AGE then GPS.oldRoute = route end", window, true) ~= nil,
        "an old one kept for the weighing")
    H.assertTrue(src:find("route.arrived or (time() - (route.t or 0)) > ROUTE_MAX_AGE", 1, true) == nil, "never dropped at login for its age")
    H.assertTrue(src:find("Utils.SafeAfter(1, GPS.DropOldRoute)", 1, true) ~= nil, "weighed once in the world")
end

local pass, fail, failures = H.runSuite("GPSOldRoute", tests)
return { pass = pass, fail = fail, failures = failures }
