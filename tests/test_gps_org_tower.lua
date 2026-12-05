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
    for _, f in ipairs({ "Walk_Kalimdor.lua", "Floors.lua", "Nav.lua" }) do H.loadModule(f, env, ns) end
    ns.GPS = { PlayerWorldPos = function() return nil end }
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

local pass, fail, failures = H.runSuite("GPSOrgTower", tests)
return { pass = pass, fail = fail, failures = failures }
