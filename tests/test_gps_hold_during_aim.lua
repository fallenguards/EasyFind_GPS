-- A route put on hold while the arrow takes its aim: the follower's own
-- walk request starts a plan, and a route whose walks are not worked out
-- yet is on hold from then (GPS.Finding). The arrow reads its route before
-- the aim, and a rebuilt route is on hold before the surfaces draw it.
local H = require("Harness")

local function Source(rel)
    local f = assert(io.open(H.Path(rel), "rb"))
    local src = f:read("*a"):gsub("\r\n", "\n")
    f:close()
    return src
end

local function Cut(src, from, to)
    local s = assert(src:find(from, 1, true), from)
    local _, e = assert(src:find(to, s, true))
    return src:sub(s, e)
end

-- The arrow over a follower whose reading asks for a walk: the route is on
-- hold from that call on, as GPS.DrawWalk leaves it.
local function fresh()
    local env = H.newEnv()
    local ns = H.newNs(env)
    env.EasyFind._ns = ns
    local function Lenient(f)
        if not getmetatable(f) then
            setmetatable(f, { __index = function(_, k)
                if type(k) == "string" and k:match("^%u") then return function() end end
            end })
        end
        return f
    end
    local frames = {}
    env.CreateFrame = function(kind, name)
        local f = Lenient(H.newFrame())
        f.kind, f.name = kind, name
        f.CreateTexture = function() return Lenient(H.newFrame()) end
        f.CreateFontString = function() return Lenient(H.newFrame()) end
        frames[#frames + 1] = f
        return f
    end
    env.UIParent = H.newFrame()
    env.UIParent.GetSize = function() return 1920, 1080 end
    env.UIParent.GetEffectiveScale = function() return 1 end
    env.C_Timer = { After = function() end, NewTicker = function() return { Cancel = function() end } end }
    env.InCombatLockdown = function() return false end
    env.GetPlayerFacing = function() return 0 end
    env.EasyFind.db = {}
    env._G = env
    local route = { dest = { name = "Brill" }, steps = { { kind = "travel", text = "Walk to Brill" } }, active = 1 }
    local w = { route = route, hold = false, readings = 0, lines = {} }
    local gps = {
        CurrentRoute = function() return route end,
        ShownRoute = function() if w.hold then return nil end return route end,
        ArrowBoxShown = function() return true end,
        BoxLineShown = function() return true end,
        StepText = function(step) return step and step.text or "" end,
        DistanceText = function(yards) return yards .. " yd" end,
    }
    ns.GPS = gps
    -- The plate's lines as shipped: a route of nil is indexed there.
    local penv = setmetatable({ WorldPin = {}, sformat = string.format,
        ns = { L = setmetatable({}, { __index = function(_, k) return k .. " %s" end }), GPS = gps } }, { __index = _G })
    assert(load(Cut(Source("WorldPin.lua"), "function WorldPin.PlateLines(route, yards)", "\nend\n"), "=plate", "t", penv))()
    ns.GPSWorldPin = {
        NewPlate = function() return Lenient(H.newFrame()) end,
        Tint = function() end,
        PlateLines = function(r, yards)
            w.lines[#w.lines + 1] = { route = r, text = (penv.WorldPin.PlateLines(r, yards)) }
            return penv.WorldPin.PlateLines(r, yards)
        end,
        FillPlate = function() end,
        SetPlateLink = function() end, SetPlateBar = function() end,
    }
    ns.GPSFollow = {
        Now = function()
            w.readings = w.readings + 1
            if w.asksAWalk then w.hold = true end
            return { ci = 1, px = 0, py = 0, tx = 100, ty = 0, straight = 100 }
        end,
        Axes = function() return { 1, 0, 0, 1 } end,
    }
    H.loadModule("Arrow.lua", env, ns)
    w.Arrow = ns.GPSArrow
    function w.arrow()
        for _, f in ipairs(frames) do if f.name == "EasyFindGPSArrow" then return f end end
    end
    function w.tick() w.Arrow._driver:GetScript("OnUpdate")(w.Arrow._driver, 1) end
    return w
end

local tests = {}

function tests.aRoutePutOnHoldWhileTheAimIsTakenThrowsNothing()
    local w = fresh()
    w.asksAWalk = true
    w.Arrow:Refresh()
    H.assertTrue(w.hold, "the reading put the route on hold")
    H.assertEq(#w.lines, 1)
    H.assertEq(w.lines[1].route, w.route, "the plate is filled from the route read before the aim")
    H.assertEq(w.lines[1].text, "Walk to Brill")
    H.assertTrue(w.arrow():IsShown())
end

function tests.onHoldTheArrowHidesAndTakesNoAim()
    local w = fresh()
    w.Arrow:Refresh()
    H.assertTrue(w.arrow():IsShown())
    local readings, filled = w.readings, #w.lines
    w.hold = true
    w.tick()
    H.assertFalse(w.arrow():IsShown(), "nothing of a route on hold shows")
    H.assertEq(w.readings, readings, "no reading asked of the follower")
    H.assertEq(#w.lines, filled)
    w.hold = false
    w.tick()
    H.assertTrue(w.arrow():IsShown(), "shown again once the route is")
end

-- AfterRoute counts a job at once, so the route is on hold when TrackStep
-- redraws the surfaces: the other order showed a route not ready for a
-- pass, and the arrow's follower asked a walk of the planner in it.
function tests.aRebuiltRouteIsOnHoldBeforeTheSurfacesDrawIt()
    local src = Source("GPS.lua")
    local bodies = {
        Cut(src, "function GPS.Rerouted(route, via, steps, total, advice)", "\nend\n"),
        Cut(src, "function GPS.StopAdded(route, via, tip, steps, total, advice)", "\nend\n"),
        Cut(src, "function GPS:TakeOtherWay(other)", "\nend\n"),
    }
    for i, body in ipairs(bodies) do
        local hold = assert(body:find("AfterRoute(", 1, true), "path " .. i .. " draws its walks")
        local draw = assert(body:find("TrackStep(1)", 1, true), "path " .. i .. " tracks its first step")
        H.assertTrue(hold < draw, "path " .. i .. ": on hold first")
    end
    local count = 0
    for hold, draw in src:gmatch("\n%s+GPS%.Replanned%(route, steps, total, advice%)(.-)(TrackStep%(1%))") do
        count = count + 1
        H.assertTrue(draw ~= nil and hold:find("AfterRoute(", 1, true) ~= nil,
            "rebuild " .. count .. ": its walks are asked for before its first step is tracked")
    end
    H.assertEq(count, 3, "every rebuild that keeps the route")
end

local pass, fail, failures = H.runSuite("GPS hold during aim", tests)
return { pass = pass, fail = fail, failures = failures }
