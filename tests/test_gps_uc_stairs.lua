-- Undercity's stairs up to its auction house (Forever, 2026-12-07: "the AH
-- is literally on the same floor i'm currently on, but up a few yds on a
-- ramp. pointless notification"): they rise 14 to 18 yd over a lower level
-- but are walked straight up, so the walk stays one step and the beacon
-- marks no height. A climb is a tower's spiral (test_gps_org_tower.lua).
local H = require("Harness")
local Inflate = require("Inflate")

-- Map 1458 to world, from the data's own pairs (wx from y, wy from x).
local function World(x, y) return 1873.7 - 631.4 * y, 874.1 - 960.3 * x end
local AH = { World(0.6047, 0.4645) }     -- the auction house (-61)
local RING = { 1557, 278 }               -- the ring beside it (-43), where he set out

local function Steps(from, to, name)
    local env = H.newEnv()
    local ns = H.newNs(env)
    env.EasyFind._ns = ns
    ns.Caps = { forever = true }
    env.C_EncodingUtil = { DecodeBase64 = Inflate.DecodeBase64, DecompressString = function(s) return Inflate.Raw(s) end }
    env.GetSubZoneText = function() return "" end
    env.GetZoneText = function() return "" end
    env.GetLocale = function() return "enUS" end
    env.GetTime = function() return 0 end
    env.C_Map = { GetMapInfo = function() return { name = "" } end, GetBestMapForUnit = function() return 1458 end }
    for _, f in ipairs({ "Walk_EasternKingdoms.lua", "Floors_Forever.lua", "Floors.lua", "Nav.lua", "Locales/enUS.lua",
                         "Data_Forever.lua", "Route.lua" }) do
        H.loadModule(f, env, ns)
    end
    local Route = ns.GPSRoute
    local go = { ci = 0, wx = to[1], wy = to[2], m = 1458, x = 0.6, y = 0.46 }
    H.assertNotNil(Route.WalkPath(0, from[1], from[2], to[1], to[2]), "a way to " .. name)
    local steps = { { kind = "travel", text = "Walk to " .. name, goalName = name, mapID = 1458, go = go, arrive = go, sec = 30 } }
    local env2 = { zoneAt = function() return 1458, "Undercity" end, isCity = function() return true end,
                   mapPos = function() return 0.6, 0.46 end, startCity = { map = 1458, name = "Undercity" } }
    local out = Route.SplitWalks(steps, { ci = 0, wx = from[1], wy = from[2] }, ns.GPSData, env2)
    return out
end

local tests = {}

function tests.upTheStairsToTheRing_oneStep_noHeight()
    local out = Steps(AH, RING, "the ring")
    H.assertEq(#out, 1)
    H.assertEq(out[1].text, "Walk to the ring")
    H.assertNil(out[1].rise, "no height for the beacon")
end

function tests.downToTheAuctionHouse_oneStep()
    local out = Steps(RING, AH, "Auction House")
    H.assertEq(#out, 1)
    H.assertEq(out[1].text, "Walk to Auction House", "no \"Go down to\"")
end

local pass, fail, failures = H.runSuite("GPSUndercityStairs", tests)
return { pass = pass, fail = fail, failures = failures }
