-- Orgrimmar's flight tower (Forever, 2026-11-25: "why does our gps refuse
-- to tell players to jump off the flight path tower in org? always takes
-- roundabout way"). Walks took drops up to the highest fall measured (26.2
-- yd, Forever hides health amounts); the tower's sides drop 35-50 yd. The
-- grids now take drops up to 50 yd (his cap: about two thirds of max
-- health by the game's fall rule, death near 69 yd).
local H = require("Harness")
local Inflate = require("Inflate")

local DORAS = { 1676.25, -4313.45 }   -- the flight master, on the tower's top (61.7)
local BELOW = { 1676.3, -4290.0 }     -- the ground west of the tower (about 26)

local function Load()
    local env = H.newEnv()
    local ns = H.newNs(env)
    env.EasyFind._ns = ns
    ns.Caps = { forever = true }
    env.C_EncodingUtil = { DecodeBase64 = Inflate.DecodeBase64, DecompressString = function(s) return Inflate.Raw(s) end }
    env.GetSubZoneText = function() return "" end
    env.GetZoneText = function() return "" end
    env.GetLocale = function() return "enUS" end
    for _, f in ipairs({ "Walk_Kalimdor.lua", "Floors_Forever.lua", "Floors.lua", "Nav.lua" }) do H.loadModule(f, env, ns) end
    ns.GPS = { PlayerWorldPos = function() return nil end }
    ns._env = env
    return ns
end

local tests = {}

function tests.theGrid_takesDropsUpTo50Yards()
    local _, survive = Load().GPSNav.DropHeights(1)
    H.assertEq(survive, 50, "the highest drop a walk takes")
end

function tests.offTheTower_aWalkJumps_notRoundTheRamp()
    local Nav = Load().GPSNav
    local straight = math.sqrt((DORAS[1] - BELOW[1]) ^ 2 + (DORAS[2] - BELOW[2]) ^ 2)
    Nav.SetDropLimit(50)
    local jump = Nav.Walk(1, DORAS[1], DORAS[2], BELOW[1], BELOW[2])
    Nav.SetDropLimit(nil)
    local safe = Nav.Walk(1, DORAS[1], DORAS[2], BELOW[1], BELOW[2])
    H.assertTrue(jump ~= nil and jump < straight * 2, ("off the side: %s yd for %.0f straight"):format(tostring(jump), straight))
    H.assertTrue(safe ~= nil and safe > jump * 2, ("without hurting drops, the ramp: %s yd"):format(tostring(safe)))
end

-- The bake lost the deck beside the stairwell and the spiral's last pieces
-- (its joint to the north arm, the arm's corner, the east arm onto the
-- deck): drawn in (dev/tools/navmesh paths.txt). Where he stood (2026-12-05,
-- 46.4, 64.8) the walk set out on the spiral and wound round, 359 yd for 17.
local WHERE_HE_STOOD = { 1667.4, -4331.8 }
-- In at the spiral's foot the way he walked (/efd floortrack, 2026-12-05).
local FOOT = { { 1654.8, -4346.9 }, { 1655.5, -4352.0 }, { 1657.7, -4352.5 }, { 1660.7, -4350.5 },
               { 1663.7, -4345.6 }, { 1666.8, -4340.4 }, { 1668.3, -4336.7 } }

local function Length(pts)
    local len = 0
    for k = 3, #pts, 2 do len = len + math.sqrt((pts[k] - pts[k - 2]) ^ 2 + (pts[k + 1] - pts[k - 1]) ^ 2) end
    return len
end

function tests.besideTheStairwell_theDeckIsThere()
    local pts = Load().GPSNav.Path(1, WHERE_HE_STOOD[1], WHERE_HE_STOOD[2], DORAS[1], DORAS[2])
    H.assertNotNil(pts, "a way on foot")
    H.assertTrue(Length(pts) < 40, ("straight across the deck: %.0f yd"):format(Length(pts)))
end

function tests.fromTheSpiralsFoot_theWayWindsUpInsideTheTower()
    local Nav = Load().GPSNav
    -- A yard a step, as the client feeds him.
    for i = 2, #FOOT do
        local a, b = FOOT[i - 1], FOOT[i]
        local n = math.ceil(math.max(math.abs(b[1] - a[1]), math.abs(b[2] - a[2])))
        for k = 0, n do Nav.Track(1, a[1] + (b[1] - a[1]) * k / n, a[2] + (b[2] - a[2]) * k / n) end
    end
    H.assertEq(Nav._track.how, "walked", "followed in at the foot")
    local f = FOOT[#FOOT]
    local pts = Nav.Path(1, f[1], f[2], DORAS[1], DORAS[2])
    H.assertNotNil(pts, "a way up")
    local far = 0
    for k = 1, #pts, 2 do far = math.max(far, math.sqrt((pts[k] - 1675) ^ 2 + (pts[k + 1] + 4330) ^ 2)) end
    H.assertTrue(far < 30, ("up the spiral, never out of the tower: %.0f yd from its middle at the most"):format(far))
    H.assertTrue(Length(pts) > 100 and Length(pts) < 200, ("round the spiral's turns: %.0f yd up"):format(Length(pts)))
end

-- The arrow and its follower up the tower, the player fed a yard a step.
-- The spiral's loops lie over one another 25 yd apart, the arrow's reach:
-- it pointed behind him most of the way up, and the follower put him a
-- loop back (2026-12-05: "arrow pointing complete opp direction").
local VALLEY = { 1625.6, -4407.2 }   -- where he set out, 51.8, 69.3 in the Valley of Strength
-- His climb (/efd floortrack, 2026-12-05 13:12:07-26): four tight loops, the
-- grid's three wider; off the top onto the deck.
local CLIMB = { { 1654.8, -4346.9 }, { 1655.0, -4348.3 }, { 1655.5, -4352.0 }, { 1657.7, -4352.5 }, { 1660.7, -4350.5 },
                { 1663.7, -4345.6 }, { 1664.9, -4344.9 }, { 1666.8, -4340.4 }, { 1667.6, -4337.9 }, { 1668.3, -4336.7 },
                { 1670.8, -4333.3 }, { 1673.2, -4331.9 }, { 1677.4, -4334.9 }, { 1675.7, -4338.8 }, { 1673.2, -4339.6 },
                { 1671.9, -4339.1 }, { 1670.4, -4336.6 }, { 1670.5, -4333.8 }, { 1674.0, -4331.8 }, { 1677.1, -4334.4 },
                { 1677.2, -4335.8 }, { 1674.1, -4340.0 }, { 1671.4, -4339.9 }, { 1669.3, -4336.5 }, { 1671.4, -4332.8 },
                { 1673.5, -4331.0 }, { 1676.2, -4331.3 }, { 1677.3, -4332.1 }, { 1677.9, -4337.4 }, { 1673.8, -4338.9 },
                { 1672.4, -4338.8 }, { 1671.1, -4338.3 }, { 1670.0, -4333.1 }, { 1669.7, -4329.3 }, { 1667.9, -4327.4 } }

local function PathObj(pts, zs)
    local cum = { 0 }
    for v = 2, #pts / 2 do
        cum[v] = cum[v - 1] + math.sqrt((pts[2 * v - 1] - pts[2 * v - 3]) ^ 2 + (pts[2 * v] - pts[2 * v - 2]) ^ 2)
    end
    return { pts = pts, cum = cum, len = cum[#cum], time = cum[#cum], zs = zs }
end

-- The arrow on a walk to Doras from (sx, sy); Walk(x, y) moves the player
-- there and gives the arrow's spot, how far along the walk he is matched.
local function Arrow(sx, sy)
    local ns = Load()
    local Nav = ns.GPSNav
    local now, player = { t = 100 }, { x = sx, y = sy }
    local E = ns._env
    E.UIParent = H.newFrame()
    E.GetTime = function() return now.t end
    E.IsIndoors = function() return false end
    local route = { steps = { { kind = "travel", go = { ci = 1, wx = DORAS[1], wy = DORAS[2] } } }, active = 1,
                    from = { ci = 1, wx = sx, wy = sy } }
    ns.GPS = { CurrentRoute = function() return route end, ShownRoute = function() return route end, PlayerWorldPos = function() return 1, player.x, player.y end,
               DrawWalk = function() return false end }
    ns.GPSRoute = { WalkPath = function(ci, ax, ay, bx, by)
        local pts, _, _, _, _, _, zs = Nav.Path(ci, ax, ay, bx, by)
        return pts and PathObj(pts, zs) or false
    end }
    H.loadModule("Follow.lua", E, ns)
    H.loadModule("Arrow.lua", E, ns)
    -- Found again from the step's start, matched afresh (a new route).
    local function Again()
        local copy = {}
        for k, v in pairs(route) do copy[k] = v end
        route = copy
    end
    return function(x, y, again)
        if again then Again() end
        player.x, player.y, now.t = x, y, now.t + 0.15
        Nav.Track(1, x, y)
        local _, _, ax, ay = ns.GPSArrow._Aim()
        local f = ns.GPSFollow.Now()
        return ax, ay, f and f.along
    end, Nav
end

-- Degrees between the arrow and the way walked on from (x, y) to (nx, ny).
local function Off(x, y, nx, ny, ax, ay)
    local tx, ty, px, py = nx - x, ny - y, ax - x, ay - y
    local tl, al = math.sqrt(tx * tx + ty * ty), math.sqrt(px * px + py * py)
    if tl == 0 or al < 1 then return 180 end
    return math.deg(math.acos(math.max(-1, math.min(1, (tx * px + ty * py) / (tl * al)))))
end

function tests.upTheTower_theArrowLeadsAlongTheWalk_neverBehind()
    local Walk, Nav = Arrow(VALLEY[1], VALLEY[2])
    local plan = PathObj(Nav.Path(1, VALLEY[1], VALLEY[2], DORAS[1], DORAS[2]))
    local pts, cum = plan.pts, plan.cum
    local function At(along)
        local s = 1
        while s < #pts / 2 - 1 and cum[s + 1] < along do s = s + 1 end
        local l = cum[s + 1] - cum[s]
        local t = l > 0 and math.min(1, (along - cum[s]) / l) or 0
        return pts[2 * s - 1] + t * (pts[2 * s + 1] - pts[2 * s - 1]), pts[2 * s] + t * (pts[2 * s + 2] - pts[2 * s])
    end
    local wrong, back = {}, {}
    local last = 0
    for d = 0, math.floor(plan.len) - 2 do
        local x, y = At(d)
        -- The way the walk goes over the next yards: a bend within reach is rounded.
        local nx, ny = At(d + 3)
        local ax, ay, along = Walk(x, y)
        if Off(x, y, nx, ny, ax, ay) > 100 then wrong[#wrong + 1] = d end
        if along < last - 3 then back[#back + 1] = d end
        last = along
    end
    H.assertEq(#wrong, 0, "yards the arrow pointed away from the walk: " .. table.concat(wrong, " "))
    H.assertEq(#back, 0, "yards the follower put him back a loop: " .. table.concat(back, " "))
end

function tests.hisClimb_theArrowTurnsWithHim()
    local Walk = Arrow(CLIMB[1][1], CLIMB[1][2])
    local track = {}
    for i = 2, #CLIMB do
        local a, b = CLIMB[i - 1], CLIMB[i]
        local n = math.max(1, math.ceil(math.sqrt((b[1] - a[1]) ^ 2 + (b[2] - a[2]) ^ 2)))
        for k = i == 2 and 0 or 1, n do track[#track + 1] = { a[1] + (b[1] - a[1]) * k / n, a[2] + (b[2] - a[2]) * k / n } end
    end
    local run, worst = 0, 0
    for j = 1, #track do
        local p, q = track[j], track[math.min(#track, j + 2)]
        local ax, ay = Walk(p[1], p[2])
        if Off(p[1], p[2], q[1], q[2], ax, ay) > 100 then run = run + 1 else run = 0 end
        worst = math.max(worst, run)
    end
    -- Only round the grid's corners, where his loop and the grid's part.
    H.assertTrue(worst <= 4, ("the arrow pointed away from his way %d yd running"):format(worst))
end

-- His second climb (/efd floortrack, 2026-12-05 18:21:31-56). On its first
-- turn the walk was found again and matched afresh to the deck over him,
-- then put him on the top turn while he was on the second: the follower
-- went by the map alone. It counts the height of his floor now.
local CLIMB2 = { { 1661.3, -4353.3 }, { 1661.9, -4352.0 }, { 1663.2, -4349.4 }, { 1664.2, -4346.7 }, { 1665.4, -4344.0 },
                 { 1666.0, -4342.6 }, { 1666.6, -4341.3 }, { 1667.8, -4338.7 }, { 1668.5, -4337.3 }, { 1669.2, -4336.0 },
                 { 1669.8, -4334.8 }, { 1670.5, -4333.5 }, { 1672.2, -4332.0 }, { 1674.7, -4331.6 }, { 1677.2, -4332.4 },
                 { 1677.7, -4333.7 }, { 1678.0, -4335.2 }, { 1677.9, -4336.6 }, { 1677.2, -4337.9 }, { 1676.2, -4338.9 },
                 { 1674.9, -4339.5 }, { 1672.2, -4340.9 }, { 1671.3, -4341.5 }, { 1669.3, -4340.9 }, { 1670.6, -4338.5 },
                 { 1670.0, -4335.8 }, { 1671.3, -4333.3 }, { 1673.7, -4332.2 }, { 1676.0, -4333.6 }, { 1676.8, -4334.8 },
                 { 1677.1, -4336.1 }, { 1676.8, -4337.5 }, { 1675.8, -4338.4 }, { 1674.6, -4338.8 }, { 1673.3, -4338.7 },
                 { 1671.9, -4338.3 }, { 1670.8, -4337.4 }, { 1669.8, -4335.3 }, { 1671.4, -4333.1 }, { 1674.1, -4332.4 },
                 { 1675.5, -4332.5 }, { 1676.7, -4333.1 }, { 1677.3, -4335.6 }, { 1676.0, -4338.2 }, { 1675.0, -4339.3 },
                 { 1673.6, -4339.4 }, { 1671.1, -4338.4 }, { 1669.4, -4336.2 }, { 1668.5, -4333.5 }, { 1667.4, -4331.5 },
                 { 1665.9, -4331.1 }, { 1665.1, -4330.8 }, { 1665.9, -4328.8 }, { 1667.7, -4326.7 }, { 1668.6, -4325.7 },
                 { 1669.6, -4324.7 }, { 1671.9, -4323.4 }, { 1673.0, -4322.6 }, { 1673.6, -4321.2 }, { 1675.1, -4319.1 } }

function tests.hisSecondClimb_foundAgainOnTheFirstTurn_staysOnHisTurn()
    local Walk = Arrow(CLIMB2[1][1], CLIMB2[1][2])
    local track = {}
    for i = 2, #CLIMB2 do
        local a, b = CLIMB2[i - 1], CLIMB2[i]
        local n = math.max(1, math.ceil(math.sqrt((b[1] - a[1]) ^ 2 + (b[2] - a[2]) ^ 2)))
        for k = i == 2 and 0 or 1, n do track[#track + 1] = { a[1] + (b[1] - a[1]) * k / n, a[2] + (b[2] - a[2]) * k / n } end
    end
    local run, worst, again, matched = 0, 0, false, nil
    for j = 1, #track - 2 do
        local p, q = track[j], track[j + 2]
        local now = not again and (p[1] - 1669.2) ^ 2 + (p[2] + 4336.0) ^ 2 < 1
        local ax, ay, along = Walk(p[1], p[2], now)
        if now then again, matched = true, along end
        if Off(p[1], p[2], q[1], q[2], ax, ay) > 100 then run = run + 1 else run = 0 end
        worst = math.max(worst, run)
    end
    H.assertTrue(matched ~= nil and matched < 60, ("found again on the first turn: %.0f yd along"):format(matched or -1))
    H.assertTrue(worst <= 2, ("the arrow pointed away from his way %d yd running"):format(worst))
end

-- Where he left the spiral the floor carried along his climb is the top:
-- the grid lacked his third turn's inner squares (55, 56), lost a turn
-- there and sent him round once more, 67 yd for 21.
function tests.offTheSpiralsTop_theWalkGoesStraightToDoras()
    local Nav = Load().GPSNav
    for i = 2, #CLIMB do
        local a, b = CLIMB[i - 1], CLIMB[i]
        local n = math.max(1, math.ceil(math.sqrt((b[1] - a[1]) ^ 2 + (b[2] - a[2]) ^ 2)))
        for k = 0, n do Nav.Track(1, a[1] + (b[1] - a[1]) * k / n, a[2] + (b[2] - a[2]) * k / n) end
    end
    local top = CLIMB[#CLIMB - 1]
    local pts = Nav.Path(1, top[1], top[2], DORAS[1], DORAS[2])
    H.assertNotNil(pts, "a way to Doras")
    H.assertTrue(Length(pts) < 40, ("over the deck: %.0f yd"):format(Length(pts)))
end

-- Up the tower: a step to the tower, then one up it (2026-12-05: "why
-- don't you have steps separated into 'Walk to flight tower.' and 'Climb up
-- tower to Doras.'"); off its top: a step down it, then the rest.
local function Steps(from, to, name, before)
    local ns = Load()
    local E = ns._env
    E.GetTime = function() return 0 end
    E.C_Map = { GetMapInfo = function() return { name = "" } end, GetBestMapForUnit = function() return 1454 end }
    for _, f in ipairs({ "Locales/enUS.lua", "Data_Forever.lua", "Route.lua" }) do H.loadModule(f, E, ns) end
    local Route = ns.GPSRoute
    local go = { ci = 1, wx = to[1], wy = to[2], m = 1454, x = 0.45, y = 0.64 }
    H.assertNotNil(Route.WalkPath(1, from[1], from[2], to[1], to[2]), "a way to " .. name)
    local steps = { { kind = "travel", text = "Walk to " .. name, goalName = name, mapID = 1454, go = go, arrive = go, sec = 30 } }
    if before then table.insert(steps, 1, before) end
    local out = Route.SplitWalks(steps, { ci = 1, wx = from[1], wy = from[2] }, ns.GPSData,
        { zoneAt = function() return 1454, "Orgrimmar" end, isCity = function() return true end,
          mapPos = function() return 0.45, 0.64 end, startCity = { map = 1454, name = "Orgrimmar" } })
    local texts = {}
    for i = before and 2 or 1, #out do texts[#texts + 1] = out[i].text end
    return texts, out, ns
end

function tests.theWalkUpTheTower_isAStepToItThenOneUpIt()
    local texts, out = Steps(VALLEY, DORAS, "Doras")
    H.assertEq(table.concat(texts, " / "), "Walk to the flight tower / Climb up the tower to Doras")
    -- At the way in he walked through (his floortrack, 18:21:31: the first
    -- square with floors over it), not the ramp's first bend in the
    -- tower's middle, where the game's marker stood (snip 190124).
    local foot = out[1].arrive
    local d = math.sqrt((foot.wx - 1664.0) ^ 2 + (foot.wy + 4347.5) ^ 2)
    H.assertTrue(d < 5, ("the first ends at the way in: %.1f yd off it (%.1f, %.1f)"):format(d, foot.wx, foot.wy))
    -- A route kept from the first cut (its step ended in the tower's middle) is planned again.
    local Route = select(3, Steps(VALLEY, BELOW, "x")).GPSRoute
    H.assertFalse(Route.StaleClimbs(out), "cut by the rule now")
    H.assertTrue(Route.StaleClimbs({ { climbSplit = true }, { climbSplit = true } }), "cut by the first rule")
end

function tests.offTheTowersTop_aStepDownItThenTheRest()
    local landed = { kind = "taxi", text = "Fly to Orgrimmar", arrive = { ci = 1, wx = DORAS[1], wy = DORAS[2], m = 1454, x = 0.45, y = 0.64 } }
    local texts = Steps(DORAS, VALLEY, "the bank", landed)
    H.assertEq(table.concat(texts, " / "), "Go down the flight tower / Walk to the bank")
end

-- The game's marker stands on the ground under a waypoint, whatever height
-- it is given (/efd waypointz, 2026-12-05: kept 61.7, moved 0 px): the
-- beacon marks how far up the step's end is, down to nothing on the deck.
local function UpYards(ns, player)
    local fh = assert(io.open(H.Path("WorldPin.lua"), "rb"))
    local src = fh:read("*a")
    fh:close()
    local s = assert(src:find("local function UpYards", 1, true), "UpYards")
    local e = select(2, assert(src:find("WorldPin._UpYards = UpYards", s, true)))
    local env = setmetatable({ WorldPin = {}, UP_MIN = 3, ns = { GPSNav = ns.GPSNav,
        GPS = { PlayerWorldPos = function() return 1, player.x, player.y end } } }, { __index = _G })
    assert(load(src:sub(s, e), "=WorldPin.lua", "t", env))()
    return env.WorldPin._UpYards
end

function tests.upTheTower_theBeaconSaysHowFarUp()
    local _, out, ns = Steps(VALLEY, DORAS, "Doras")
    local climb = out[#out]
    H.assertNotNil(climb.rise, "the climb's heights")
    H.assertTrue(climb.rise.top > 55 and climb.rise.foot < 45, ("top %s, foot %s"):format(tostring(climb.rise.top), tostring(climb.rise.foot)))
    -- A route kept through a reload from before the marks: split again, its heights come back.
    climb.rise = nil
    ns.GPSRoute.SplitWalks(out, { ci = 1, wx = VALLEY[1], wy = VALLEY[2] }, ns.GPSData,
        { zoneAt = function() return 1454, "Orgrimmar" end, isCity = function() return true end,
          mapPos = function() return 0.45, 0.64 end, startCity = { map = 1454, name = "Orgrimmar" } })
    H.assertNotNil(climb.rise, "a kept route's climb gets its heights")
    local player = { x = CLIMB[1][1], y = CLIMB[1][2] }
    local Up = UpYards(ns, player)
    local Nav = ns.GPSNav
    local first, low, last
    for i = 2, #CLIMB do
        local a, b = CLIMB[i - 1], CLIMB[i]
        local n = math.max(1, math.ceil(math.sqrt((b[1] - a[1]) ^ 2 + (b[2] - a[2]) ^ 2)))
        for k = 0, n do
            player.x, player.y = a[1] + (b[1] - a[1]) * k / n, a[2] + (b[2] - a[2]) * k / n
            Nav.Track(1, player.x, player.y)
            local up = Up(climb)
            first = first or up
            if up then low = math.min(low or up, up) end
            last = up
        end
    end
    H.assertTrue(first and first >= 20, ("at the foot: %s yd up"):format(tostring(first)))
    H.assertTrue(low and low < first - 10, ("less as he climbs: %s"):format(tostring(low)))
    H.assertNil(last, "none on the deck")
end

function tests.aWalkOnTheLevel_staysOneStep()
    local texts = Steps(VALLEY, BELOW, "the tower's foot")
    H.assertEq(table.concat(texts, " / "), "Walk to the tower's foot")
end

local pass, fail, failures = H.runSuite("GPSOrgTower", tests)
return { pass = pass, fail = fail, failures = failures }
