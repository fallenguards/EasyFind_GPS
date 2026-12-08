-- A walk to a crossing's spot not found within its room: a short search
-- from the spot's own side proves there is no way in (a lift's foot on a
-- floor of its own), and only then is a way to within reach of it taken.
-- Searched from the land, the way that does not exist flooded the whole
-- land first (Mulgore to Undercity: 1,345 of a cold plan's 1,437 tiles,
-- 10+ s to find the route, 2026-12-08). A cap on the land's search took a
-- spot within reach where a long exact way exists (Undercity's flight
-- master: 197 for 1,587, the audit of every crossing spot): never.
local H = require("Harness")

local function Source()
    local f = assert(io.open(H.Path("Route.lua"), "rb"))
    local src = f:read("*a"):gsub("\r\n", "\n")
    f:close()
    return src
end

local function Cut(src, from, to)
    local s = assert(src:find(from, 1, true), from)
    local _, e = src:find(to, s, true)
    return src:sub(s, assert(e, to))
end

-- PriceWalk over a fake walking grid. spot: what the search from the
-- spot's side finds: "none" (proven no way), "past" (open ground beyond
-- the cap) or a cost.
local function Load(spot)
    local calls = {}
    local Nav = { CostOverTime = function() return 1.5 end, Ensure = function() return true end }
    function Nav.Walk(_, _, _, _, _, opts)
        calls[#calls + 1] = { limit = opts and opts.limit, near = opts and opts.near, reverse = opts and opts.reverse }
        if opts and opts.near then return 1268, nil, 1100 end
        if opts and opts.reverse then
            if spot == "none" then return nil end
            if spot == "past" then return nil, true end
            return spot, nil, spot
        end
        if opts and opts.limit then return nil, true end
        return nil
    end
    local env = setmetatable({ ns = { GPSNav = Nav }, msqrt = math.sqrt, mhuge = math.huge, WALK_KEY = 65536 },
        { __index = _G })
    local src = Source()
    local chunk = Cut(src, "local function Dist(a, b)", "\nend\n")
        .. Cut(src, "local function TravelCost(g, d, detour)", "\nend\n")
        .. Cut(src, "local CROSSING = {", "local GOAL_NEAR = 8\n")
        .. Cut(src, "local goalOpts = {", "local ZONE_GROUND_CELLS = 64\n")
        .. Cut(src, "local function PriceWalk(g, i, j, room)", "\n    return sec, wind, g.walkNear[key]\nend\n")
        .. "\nreturn PriceWalk"
    local PriceWalk = assert(load(chunk, "=Route.lua PriceWalk", "t", env))()
    local g = {
        nodes = { { p = { ci = 1, wx = -757, wy = 392 }, kind = "start" },
                  { p = { ci = 1, wx = -1043, wy = -45 }, kind = "edgeFrom" } },
        walkSec = {}, walkWind = {}, walkNear = {}, least = {}, footless = {},
        mountUp = 2, travelSpeed = 7, detour = 1, goal = 99,
    }
    return PriceWalk, g, calls
end

local STRAIGHT = math.sqrt(286 * 286 + 437 * 437)
local CAP = (STRAIGHT * 3 + 200) * 1.5

local tests = {}

function tests.noWayIn_provenFromTheSpotThenNear()
    local PriceWalk, g, calls = Load("none")
    local sec = PriceWalk(g, 1, 2, 300)
    H.assertEq(#calls, 3)
    H.assertNil(calls[1].reverse, "the land's search, within the room")
    H.assertTrue(calls[2].reverse, "then from the spot's side")
    H.assertTrue(math.abs(calls[2].limit - CAP) < 0.01, "within three straight lines and 200 yards: " .. tostring(calls[2].limit))
    H.assertEq(calls[3].near, 40, "proven: to within reach of the spot")
    H.assertTrue(sec and sec < math.huge, "priced")
end

-- The spot on open ground: nothing proven, the walk stays past its room and
-- the solve searches it wider if it still leads.
function tests.openGround_noNearSearch()
    local PriceWalk, g, calls = Load("past")
    H.assertNil(PriceWalk(g, 1, 2, 300))
    H.assertEq(#calls, 2)
    H.assertNil(calls[2].near)
end

function tests.foundFromTheSpot_isTheWalk()
    local PriceWalk, g, calls = Load(1500)
    local sec = PriceWalk(g, 1, 2, 300)
    H.assertEq(#calls, 2, "no near search")
    H.assertTrue(math.abs(sec - (2 + 1500 / 7)) < 0.01, tostring(sec))
end

-- The solve never prices a walk without bound: within a few times its
-- least, else its least rises (three floods to Thunder Bluff's flight
-- master, 6.3 of a plan's 7.3 s, 2026-12-08).
function tests.theSolve_boundsEveryWalkByItsLeast()
    local solve = Cut(Source(), "local function Solve(g)", "\nend\n")
    H.assertTrue(solve:find("local deep = e.sec * DEEPEN + DEEPEN_SLACK\n                if deep < room then room = deep end\n"
        .. "                if not PriceWalk(g, from, path[i].node, room) then beyond = true end", 1, true) ~= nil)
    H.assertTrue(Source():find("local DEEPEN, DEEPEN_SLACK = 3, 60", 1, true) ~= nil)
end

local pass, fail, failures = H.runSuite("GpsBoardCap", tests)
return { pass = pass, fail = fail, failures = failures }
