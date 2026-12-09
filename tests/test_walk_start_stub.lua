-- A walk never opens with a stub out and back (/efd arrowflip, 2026-12-09):
-- the middle of the player's own cell was always kept as its second point,
-- behind him as often as not, and the arrow swung 175 deg each time a
-- 0.3 yd step moved him past it (five flips standing outside Booty Bay's
-- tunnel, two on a way back in Stranglethorn). Spots from that run, on the
-- shipped Forever grid.
local H = require("Harness")
local Inflate = require("Inflate")

local function Nav()
    local env = H.newEnv()
    local ns = H.newNs(env)
    env.EasyFind._ns = ns
    ns.Caps = { forever = true }
    env.C_EncodingUtil = { DecodeBase64 = Inflate.DecodeBase64, DecompressString = function(s) return Inflate.Raw(s) end }
    env.GetSubZoneText = function() return "" end
    env.GetZoneText = function() return "" end
    env.GetLocale = function() return "enUS" end
    for _, f in ipairs({ "Walk_EasternKingdoms.lua", "Floors_Forever.lua", "Floors.lua", "Nav.lua" }) do
        H.loadModule(f, env, ns)
    end
    ns.GPS = { PlayerWorldPos = function() return nil end }
    return ns.GPSNav
end

local TUNNEL = { -14297.9, 537.5 }      -- outside Booty Bay's tunnel, his arrow flipping
local KEBOK = { -14449.99, 497.90 }     -- the guide's spot for Kebok
local ROAD = { -14100, 480 }            -- the road east of the tunnel
local STV = { -12405.8, 156.0 }         -- his way back's start in Stranglethorn
local STV_TO = { -12491.9, 135.4 }      -- where that way back joined the walk

local function TurnsBack(pts)
    local ax, ay, bx, by, cx, cy = pts[1], pts[2], pts[3], pts[4], pts[5], pts[6]
    return (bx - ax) * (cx - bx) + (by - ay) * (cy - by) < 0
end

local tests = {}

function tests.aWalk_headsOnFromWhereThePlayerStands()
    local nav = Nav()
    for _, case in ipairs({ { TUNNEL, KEBOK, "the tunnel to Kebok" }, { TUNNEL, ROAD, "the tunnel to the road" },
                            { STV, STV_TO, "Stranglethorn's way back" } }) do
        local a, b = case[1], case[2]
        local pts = nav.Path(0, a[1], a[2], b[1], b[2])
        H.assertTrue(pts ~= nil and #pts >= 6, case[3] .. ": a walk of three points or more")
        H.assertFalse(TurnsBack(pts), case[3] .. ": its first stretch is not a stub turned back")
        local first = math.sqrt((pts[3] - a[1]) ^ 2 + (pts[4] - a[2]) ^ 2)
        H.assertTrue(first > 3, case[3] .. ": its second point is not the player's own cell (" .. first .. " yd)")
    end
end

local pass, fail, failures = H.runSuite("WalkStartStub", tests)
return { pass = pass, fail = fail, failures = failures }
