-- A route is held until it is whole (2026-12-11: "i really don't like the
-- gps still showing the old routing while the new one is pending", "it just
-- shows like a straight line as the crow flies and wrong instructions ...
-- i dont get why we are doing this instead of holding until ready"). While
-- a way is found in place of the shown one, or its walks are still being
-- worked out, the surfaces show no route, only "Finding a way to ...".
-- A walk the follower asks for from where the player stands (strayed off
-- the route) still draws faint while it is worked out.
local H = require("Harness")
local Inflate = require("Inflate")

local tests = {}

local function Read(rel)
    local f = assert(io.open(H.Path(rel), "rb"))
    local src = f:read("*a"):gsub("\r\n", "\n")
    f:close()
    return src
end

local function Slice(src, head)
    local s = assert(src:find(head, 1, true), head .. " not in GPS.lua")
    local _, e = src:find("\nend\n", s)
    return src:sub(s, e)
end

-- GPS.Finding and GPS.ShownRoute as GPS.lua has them, over a world of
-- the test's: the route kept, the named plan, the planner and its jobs.
local function Hold()
    local w = { route = nil, busy = false, jobs = 0 }
    local GPS = { IsPlanning = function() return w.busy end }
    local env = setmetatable({ GPS = GPS, Route = function() return w.route end }, {
        __index = function(_, key)
            if key == "jobsPending" then return w.jobs end
            return _G[key]
        end,
    })
    local src = Read("GPS.lua")
    env.GetTime = function() return env.now or 100 end
    env.GPS.RUN_HOLD = 3
    for _, fn in ipairs({ "OnHold()", "BetweenHops(held)", "Finding()" }) do
        assert(load(Slice(src, "function GPS." .. fn), "=GPS.lua " .. fn, "t", env))()
    end
    assert(load(Slice(src, "function GPS.ShownRoute()"), "=GPS.lua ShownRoute", "t", env))()
    w.GPS, w.env = GPS, env
    return w
end

function tests.aRouteBeingFound_holdsTheOldOne()
    local w = Hold()
    H.assertNil(w.GPS.ShownRoute(), "no route, nothing shown")
    H.assertNil(w.GPS.Finding())
    w.route = { dest = { name = "Orgrimmar" }, ready = true }
    H.assertEq(w.GPS.ShownRoute(), w.route, "a whole route shows")
    w.GPS.planning = { name = "Booty Bay" }
    H.assertEq(w.GPS.Finding(), "Booty Bay", "the way being found is named")
    H.assertNil(w.GPS.ShownRoute(), "the old route goes while the new one is found")
    w.route.arrived = true
    H.assertNil(w.GPS.ShownRoute(), "an arrival too")
    w.GPS.planning = nil
    H.assertEq(w.GPS.ShownRoute(), w.route, "nothing found in its place: back")
end

-- A run's skip: the last node's route stays up until the next is whole.
function tests.betweenARunsHops_theLastOneStays()
    local w = Hold()
    local first = { dest = { name = "Chest run" }, ready = true }
    w.route = first
    w.GPS.run, w.env.now, w.GPS.planBegan = {}, 101, 100
    H.assertEq(w.GPS.ShownRoute(), first)
    w.GPS.planning = { name = "Chest run" }
    H.assertEq(w.GPS.ShownRoute(), first, "the next hop being planned")
    H.assertNil(w.GPS.Finding(), "no surface says a way is being found")
    H.assertEq(w.GPS.OnHold(), "Chest run", "the planner keeps its full share")
    w.GPS.planning = nil
    w.route, w.jobs = { dest = { name = "Chest run" } }, 1
    H.assertEq(w.GPS.ShownRoute(), first, "its walks being worked out")
    w.env.now = 104
    H.assertNil(w.GPS.ShownRoute(), "three seconds at most")
    w.env.now, w.jobs, w.route.ready = 101, 0, true
    H.assertEq(w.GPS.ShownRoute(), w.route, "whole: the next one")
    w.GPS.planning = { name = "Booty Bay" }
    H.assertNil(w.GPS.ShownRoute(), "another place: the old one goes")
    w.GPS.planning = { name = "Chest run" }
    w.GPS.run = nil
    H.assertNil(w.GPS.ShownRoute(), "no run: as ever")
end

function tests.aNewRoute_waitsForItsWalks()
    local w = Hold()
    w.route = { dest = { name = "Booty Bay" } }
    w.jobs = 1
    H.assertEq(w.GPS.Finding(), "Booty Bay", "its walks queued")
    H.assertNil(w.GPS.ShownRoute(), "no straight stand-ins, no steps that change")
    w.jobs, w.busy = 0, true
    H.assertNil(w.GPS.ShownRoute(), "its walks being worked out")
    w.route.ready = true
    H.assertEq(w.GPS.ShownRoute(), w.route, "whole: shown")
    H.assertNil(w.GPS.Finding())
end

-- Nothing at work and still not ready (a plan put in its walks' way):
-- shown as it is, never hidden for good.
function tests.nothingAtWork_showsTheRouteAsItIs()
    local w = Hold()
    w.route = { dest = { name = "Booty Bay" } }
    H.assertEq(w.GPS.ShownRoute(), w.route)
    w.route = { dest = { name = "Booty Bay" }, arrived = true }
    w.busy = true
    H.assertEq(w.GPS.ShownRoute(), w.route, "an arrival needs no walks")
end

function tests.everyRouteMade_isHeldUntilReady()
    local src = Read("GPS.lua")
    H.assertTrue(Slice(src, "function GPS.Replanned("):find("route.ready = nil", 1, true) ~= nil,
        "steps put in place: held again")
    H.assertTrue(Slice(src, "function GPS.Replan(route)"):find('GPS:Plan(route.dest and route.dest.name or "?",', 1, true) ~= nil,
        "a replan after a setting changed or the player strayed is named, so it holds")
    local after = Slice(src, "local function AfterRoute(onlyDraw)")
    H.assertTrue(after:find("route.ready = true\n            closing.eta = nil", 1, true) ~= nil,
        "ready once its walks are in and its steps split")
    H.assertTrue(after:find("if route and route == shownRoute and not route.ready then", 1, true) ~= nil,
        "ready at once with no walks to work out")
    H.assertTrue(src:find("route.ready = nil\n    AfterRoute(route.others ~= nil)", 1, true) ~= nil,
        "at login: held until its walks are back")
    H.assertTrue(src:find("(GPS.OnHold() and PLAN_BUDGET_MS or PLAN_BUDGET_BACK_MS)", 1, true) ~= nil,
        "walks a player waits for run at the waited-for pace")
end

function tests.everySurface_drawsTheShownRoute()
    for _, file in ipairs({ "Preview.lua", "Minimap.lua", "Arrow.lua", "WorldPin.lua", "Follow.lua" }) do
        H.assertTrue(Read(file):find("return g and g.ShownRoute and g.ShownRoute() end", 1, true) ~= nil,
            file .. " draws the shown route")
    end
    local src = Read("GPS.lua")
    H.assertTrue(src:find("local function Render(container)\n    local route = GPS.ShownRoute()", 1, true) ~= nil,
        "the page, the window and the dock")
    H.assertTrue(src:find("onRouteChanged = function(self)\n            -- A route on hold lays out as none", 1, true) ~= nil,
        "the window's layout")
    H.assertTrue(src:find("if route and GPS.Finding() then route = nil end", 1, true) ~= nil, "the time's tick")
    H.assertTrue(src:find('sformat(L["GPS_PLANNING_FMT"], GPS.Finding() or "?")', 1, true) ~= nil,
        "the label names the way being found")
    -- The tracker's section and its classic look hold it too, saying so in
    -- the title's place.
    H.assertTrue(src:find("local dash = q and \"\" or (QUEST_DASH or \"- \")\n    local route = GPS.ShownRoute()", 1, true) ~= nil,
        "the tracker's section")
    H.assertTrue(src:find("function Look.RenderEra(f)\n    local route = GPS.ShownRoute()", 1, true) ~= nil, "its classic look")
    H.assertTrue(src:find("        if GPS.Finding() then\n            -- A route being found: it says so in the title's place.", 1, true) ~= nil)
    H.assertTrue(src:find("if finding then Planner.Show(f.eraTitle) end", 1, true) ~= nil)
    H.assertNil(src:find("\n    local route = Route%(%)\n    SearchHint"), "no surface draws the route under work")
end

local function Load()
    local env = H.newEnv()
    local ns = H.newNs(env)
    env.EasyFind._ns = ns
    ns.Caps = { forever = true }
    env.C_EncodingUtil = { DecodeBase64 = Inflate.DecodeBase64, DecompressString = function(s) return Inflate.Raw(s) end }
    env.GetSubZoneText = function() return "" end
    env.GetZoneText = function() return "" end
    env.GetLocale = function() return "enUS" end
    for _, f in ipairs({ "Walk_Kalimdor.lua", "Floors.lua", "Nav.lua" }) do H.loadModule(f, env, ns) end
    ns.GPS = { PlayerWorldPos = function() return nil end }
    for _, f in ipairs({ "Locales/enUS.lua", "Data_Forever.lua", "Route.lua" }) do H.loadModule(f, env, ns) end
    return ns.GPSRoute
end

-- Thunder Bluff's lift top to its foot.
local TOP_X, TOP_Y, FOOT_X, FOOT_Y = -1197, 30, -1029, -30

function tests.aWalk_isOwedUntilItIsWorkedOut()
    local Route = Load()
    H.assertTrue(Route.WalkOwed(1, TOP_X, TOP_Y, FOOT_X, FOOT_Y), "asked for, not worked out yet")
    H.assertTrue(Route.WalkPath(1, TOP_X, TOP_Y, FOOT_X, FOOT_Y) ~= nil)
    H.assertFalse(Route.WalkOwed(1, TOP_X, TOP_Y, FOOT_X, FOOT_Y), "worked out: its own line from here on")
end

-- Where no grid can work one out, the straight line is all there is: solid.
function tests.aWalkWithNoGrid_isNotOwed()
    local Route = Load()
    H.assertFalse(Route.WalkOwed(99, 0, 0, 100, 100))
end

function tests.theFollowersStandIn_isDrawnFaint()
    local src = Read("Preview.lua")
    H.assertTrue(src:find("return nil, nil, owed and owed(ci, sx, sy, tx, ty, near, ghost) or false", 1, true) ~= nil,
        "a leg's walk says it is still owed")
    H.assertTrue(src:find("if owed then Pen(color, alpha * Preview.OWED_ALPHA, trim) end", 1, true) ~= nil,
        "a leg ahead")
    H.assertTrue(src:find("Pen(color, fromHere.owed and alpha * Preview.OWED_ALPHA or alpha, trim)", 1, true) ~= nil,
        "the leg the player is on")
    H.assertTrue(Read("Follow.lua"):find("if path == nil and owed then r.owed = owed(", 1, true) ~= nil,
        "the follower tells a walk on its way from one with no way")
end

local pass, fail, failures = H.runSuite("GPS route hold", tests)
return { pass = pass, fail = fail, failures = failures }
