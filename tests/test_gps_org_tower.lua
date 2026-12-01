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

local pass, fail, failures = H.runSuite("GPSOrgTower", tests)
return { pass = pass, fail = fail, failures = failures }
