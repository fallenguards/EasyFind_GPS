-- Hammerfall's west palisade (Forever, 2026-12-02: "you want me to walk
-- through a wall?"). Its pieces leave 2 yd gaps a post closes; the bake
-- dropped posts as too small to matter, so walks went through. Now a post
-- touching a wall piece is part of it (dev/tools/navmesh/geom.py). A cell
-- the wall splits keeps where its floors part (pack.py), so a start
-- beside the wall is on its own side.
local H = require("Harness")
local Inflate = require("Inflate")

local INSIDE = { -985.3, -3480.3 }    -- by the west watchtower (map 72.6, 35.5)
local OUTSIDE = { -985.3, -3300.0 }   -- the slope west of the wall
-- The wall's line, piece ends and posts (geometry of map 0 tile 38,33).
local WALL = { { -1032.5, -3460.6 }, { -1017.4, -3451.9 }, { -999.0, -3450.2 }, { -980.2, -3449.4 },
               { -961.5, -3450.0 }, { -942.9, -3449.9 }, { -925.6, -3452.6 } }

local function Load(caps, walk)
    local env = H.newEnv()
    local ns = H.newNs(env)
    env.EasyFind._ns = ns
    ns.Caps = { [caps or "forever"] = true }
    env.C_EncodingUtil = { DecodeBase64 = Inflate.DecodeBase64, DecompressString = function(s) return Inflate.Raw(s) end }
    env.GetSubZoneText = function() return "" end
    env.GetZoneText = function() return "" end
    env.GetLocale = function() return "enUS" end
    for _, f in ipairs({ walk or "Walk_EasternKingdoms.lua", "Floors.lua", "Nav.lua" }) do H.loadModule(f, env, ns) end
    ns.GPS = { PlayerWorldPos = function() return nil end }
    return ns
end

local function Cross(ax, ay, bx, by, cx, cy, dx, dy)
    local function Side(px, py, qx, qy, rx, ry) return (qx - px) * (ry - py) - (qy - py) * (rx - px) end
    local s1, s2 = Side(ax, ay, bx, by, cx, cy), Side(ax, ay, bx, by, dx, dy)
    local s3, s4 = Side(cx, cy, dx, dy, ax, ay), Side(cx, cy, dx, dy, bx, by)
    return s1 * s2 < 0 and s3 * s4 < 0
end

local tests = {}

function tests.outOfHammerfall_theWalkGoesRoundTheWall()
    local Nav = Load().GPSNav
    local pts = Nav.Path(0, INSIDE[1], INSIDE[2], OUTSIDE[1], OUTSIDE[2])
    H.assertTrue(pts ~= nil, "a walk out")
    local through
    for i = 3, #pts - 1, 2 do
        local ax, ay, bx, by = pts[i - 2], pts[i - 1], pts[i], pts[i + 1]
        if type(ax) == "number" and type(bx) == "number" then
            for w = 2, #WALL do
                if Cross(ax, ay, bx, by, WALL[w - 1][1], WALL[w - 1][2], WALL[w][1], WALL[w][2]) then
                    through = through or ("%.1f,%.1f to %.1f,%.1f"):format(ax, ay, bx, by)
                end
            end
        end
    end
    H.assertEq(through, nil, "no leg through the palisade")
end

local function Len(pts)
    local d = 0
    for i = 3, #pts - 1, 2 do d = d + math.sqrt((pts[i] - pts[i - 2]) ^ 2 + (pts[i + 1] - pts[i - 1]) ^ 2) end
    return d
end

-- Along the wall's south stretch (a palisade 1.7 yd thick), 2 yd either
-- side of its line: a walk to that side's far point starts on that side,
-- not round by the gate.
function tests.besideTheWall_theWalkStartsOnItsSide()
    local Nav = Load().GPSNav
    local wrong = {}
    for x = -975, -930, 1.5 do
        local wy
        for w = 2, #WALL do
            local a, b = WALL[w - 1], WALL[w]
            if x >= a[1] and x <= b[1] then wy = a[2] + (b[2] - a[2]) * (x - a[1]) / (b[1] - a[1]) end
        end
        for _, side in ipairs({ { -2, INSIDE }, { 2, OUTSIDE } }) do
            local y, goal = wy + side[1], side[2]
            local pts = Nav.Path(0, x, y, goal[1], goal[2])
            local straight = math.sqrt((goal[1] - x) ^ 2 + (goal[2] - y) ^ 2)
            if not pts or Len(pts) > straight * 1.6 + 10 then wrong[#wrong + 1] = ("%.1f,%.1f"):format(x, y) end
        end
    end
    H.assertEq(table.concat(wrong, " "), "", "starts on the far side")
end

-- A walk kept from just outside the wall is not the one from just
-- inside it, to the same place (both within one 4 yd square).
function tests.aKeptWalk_isNotTakenFromAcrossTheWall()
    local Nav = Load().GPSNav
    local out = Nav.Path(0, -960.2, -3448.2, INSIDE[1], INSIDE[2])
    H.assertTrue(out ~= nil and Len(out) > 150, "from outside: round by the gate")
    local pts = Nav.Path(0, -960.2, -3451.6, INSIDE[1], INSIDE[2])
    H.assertTrue(pts ~= nil and Len(pts) < 60, "from inside: straight to the tower")
end

-- By Hellfire Citadel (Mists' Outland) a square holds a wall's two sides
-- down a trench and the ground 98 yd above: the side rule picks between
-- the two, never over the ground (it chose a pocket with one way out).
function tests.aWallsSides_neverOutrankAnotherLevel()
    local Nav = Load("mists", "Walk_Outland_Mists.lua").GPSNav
    Nav.SetDropLimit(50)   -- full health
    local pts = Nav.Path(530, -366.9, 3121.8, -330.8, 2969.4)
    H.assertTrue(pts ~= nil and Len(pts) < 300, "across the citadel's front, not round it")
end

local pass, fail, failures = H.runSuite("GPSPalisade", tests)
return { pass = pass, fail = fail, failures = failures }
