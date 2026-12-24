-- A walk drawn while the player rides off is still found for its route.
local H = require("Harness")

local tests = {}

local function Engine()
    local env = H.newEnv()
    local ns = H.newNs(env)
    env.EasyFind._ns = ns
    ns.Caps = { forever = true }
    H.loadModule("Locales/enUS.lua", env, ns)
    local t = { tag = "T1.1", drawn = 0 }
    ns.GPSNav = {
        epoch = 0,
        Ensure = function() return true end,
        TrackTag = function() return t.tag end,
        Path = function(_, ax, ay, bx, by)
            t.drawn = t.drawn + 1
            if t.rides then t.tag = "" end
            return { ax, ay, ax + 300, ay + 300, bx, by }, 1000, 1000
        end,
    }
    H.loadModule("Route.lua", env, ns)
    return ns.GPSRoute, ns.GPSNav, t
end

local function Trip()
    return { { kind = "travel", go = { ci = 0, wx = 1000, wy = 0 } } }, { ci = 0, wx = 0, wy = 0 }
end

function tests.ridingOffWhileItIsDrawn_theRouteKeepsItsWay()
    local Route, _, t = Engine()
    local steps, start = Trip()
    t.rides = true
    Route.DrawWalks(steps, start)
    H.assertEq(t.tag, "", "the player left the start's floor meanwhile")
    Route.ShowWalks({}, steps, start)
    H.assertTrue(Route.WalkPath(0, 0, 0, 1000, 0, true), "its way, no straight line")
    H.assertTrue(Route.SaveWalk(0, 0, 0, 1000, 0), "saved with the route")
    H.assertEq(t.drawn, 1, "never searched twice")
end

function tests.anotherFloor_isSearchedAfresh()
    local Route, _, t = Engine()
    Route.WalkPath(0, 0, 0, 1000, 0)
    t.tag = "T1.2"
    H.assertTrue(Route.WalkPath(0, 0, 0, 1000, 0, true) == nil, "not the other floor's way")
    Route.WalkPath(0, 0, 0, 1000, 0)
    H.assertEq(t.drawn, 2, "searched from this floor")
end

function tests.otherSettings_neverBringBackAnOldWay()
    local Route, Nav, t = Engine()
    local steps, start = Trip()
    t.rides = true
    Route.DrawWalks(steps, start)
    Nav.epoch = 1
    Route.ShowWalks({}, steps, start)
    H.assertTrue(Route.WalkPath(0, 0, 0, 1000, 0, true) == nil, "drawn under other settings")
end

function tests.theReport_saysWhichWalksAreDrawn()
    local Route = Engine()
    local steps, start = Trip()
    H.assertEq(Route.WalksCode(steps, start), "o", "owed: a straight line on the map")
    H.assertEq(Route.LineCode(steps, start), "", "no line to outline yet")
    Route.DrawWalks(steps, start)
    H.assertEq(Route.WalksCode(steps, start), "d")
    H.assertEq(Route.LineCode(steps, start), "0:0,300:300,1000:0")
end

local pass, fail, failures = H.runSuite("GPSWalkMoving", tests)
return { pass = pass, fail = fail, failures = failures }
