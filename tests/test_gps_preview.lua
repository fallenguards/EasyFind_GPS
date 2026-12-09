-- Tests for Preview.lua: a walk's bends drawn round, its ends and
-- its straight runs where they were.
local H = require("Harness")

local function fresh()
    local env = H.newEnv()
    local ns = H.newNs(env)
    env.EasyFind._ns = ns
    H.loadModule("Preview.lua", env, ns)
    return ns.GPSPreview._RoundBends, ns.GPSPreview._Offsets
end

local function copy(t, n)
    local out = {}
    for i = 1, n do out[i] = t[i] end
    return out
end

-- The sharpest turn between two stretches, in degrees.
local function sharpest(p, n)
    local worst = 0
    for v = 3, n - 3, 2 do
        local ax, ay, bx, by = p[v] - p[v - 2], p[v + 1] - p[v - 1], p[v + 2] - p[v], p[v + 3] - p[v + 1]
        local la, lb = math.sqrt(ax * ax + ay * ay), math.sqrt(bx * bx + by * by)
        local c = math.max(-1, math.min(1, (ax * bx + ay * by) / (la * lb)))
        worst = math.max(worst, math.deg(math.acos(c)))
    end
    return worst
end

local tests = {}

-- The map's line redraws only on a change. The line from the player
-- starting on an unchanged route threw on the spot never drawn
-- (Preview.lua:705, Forever 2026-11-15).
function tests.aSpotThatComesOrGoes_isAChange()
    local env = H.newEnv()
    local ns = H.newNs(env)
    env.EasyFind._ns = ns
    H.loadModule("Preview.lua", env, ns)
    local Same = ns.GPSPreview._SameSpot
    H.assertTrue(Same(nil, nil, nil, nil, 1), "no spot then or now")
    H.assertFalse(Same(398, 238, nil, nil, 1), "a spot now, none drawn")
    H.assertFalse(Same(nil, nil, 398, 238, 1), "the spot gone")
    H.assertTrue(Same(398.2, 238, 398, 238, 1), "within the tolerance")
    H.assertFalse(Same(402, 238, 398, 238, 1), "moved")
end

function tests.aRightAngleTurnsInSmallSteps()
    local Round = fresh()
    local p, n = Round({ 0, 0, 100, 0, 100, 100 }, 6, 20)
    p = copy(p, n)
    H.assertEq(p[1], 0, "starts where it started")
    H.assertEq(p[n - 1], 100, "ends where it ended")
    H.assertEq(p[n], 100)
    H.assertTrue(sharpest(p, n) <= 16, "no turn above the step, got " .. sharpest(p, n))
    for v = 1, n, 2 do
        local away = math.sqrt((p[v] - 100) ^ 2 + p[v + 1] ^ 2)
        H.assertTrue(away >= 20 * 0.3 or v == 1 or v == n - 1, "the corner is cut, not kept")
    end
end

function tests.aStraightRunKeepsItsPoints()
    local Round = fresh()
    local _, n = Round({ 0, 0, 50, 0.5, 100, 0 }, 6, 20)
    H.assertEq(n, 6, "a turn under the threshold stays a single point")
end

function tests.aShortSideLimitsTheCut()
    local Round = fresh()
    local p, n = Round({ 0, 0, 10, 0, 10, 100 }, 6, 20)
    p = copy(p, n)
    H.assertTrue(p[3] >= 5, "never cut back past half the short side, got " .. p[3])
end

-- Each corner of a strip lies h from both stretches it joins, so the strips
-- meet edge to edge and each one's edges run parallel to it.
function tests.stripCornersSitOnBothEdges()
    local Round, Offsets = fresh()
    local p, n = Round({ 0, 0, 100, 0, 140, 60, 260, 40 }, 8, 20)
    p = copy(p, n)
    local h = 5
    local ox, oy = Offsets(p, n, h)
    local function away(k, s)   -- corner k's distance from stretch s's line
        local x1, y1, x2, y2 = p[2 * s - 1], p[2 * s], p[2 * s + 1], p[2 * s + 2]
        local dx, dy = x2 - x1, y2 - y1
        local cx, cy = p[2 * k - 1] + ox[k], p[2 * k] + oy[k]
        return math.abs((cx - x1) * dy - (cy - y1) * dx) / math.sqrt(dx * dx + dy * dy)
    end
    for k = 1, n / 2 do
        if k > 1 then H.assertTrue(math.abs(away(k, k - 1) - h) < 1e-6, "corner " .. k .. " on the stretch before") end
        if k < n / 2 then H.assertTrue(math.abs(away(k, k) - h) < 1e-6, "corner " .. k .. " on the stretch after") end
    end
end

-- A leg running off the open map is drawn up to its edge, not dropped.
function tests.aLegOffTheMapIsCutAtItsEdge()
    local env = H.newEnv()
    local ns = H.newNs(env)
    env.EasyFind._ns = ns
    H.loadModule("Preview.lua", env, ns)
    local OnMap = ns.GPSPreview._OnMap
    local t0, t1 = OnMap(0.5, 0.5, 1.5, 0.5)
    H.assertEq(t0, 0)
    H.assertEq(t1, 0.5, "cut where it leaves the map")
    t0, t1 = OnMap(-1, 0.25, 1, 0.25)
    H.assertEq(t0, 0.5, "starts where it comes onto the map")
    H.assertEq(t1, 1)
    H.assertNil(OnMap(1.2, 0, 1.2, 1), "nothing of it on the map")
end

-- The pen and the canvas spots of Preview.lua, on a canvas of 1000 by 800
-- with a stand-in drawer that keeps each piece it is handed.
local function LoadPen()
    local f = assert(io.open(H.Path("Preview.lua"), "rb"))
    local src = f:read("*a"):gsub("\r\n", "\n")
    f:close()
    local s = assert(src:find("local legPts = {}", 1, true))
    local e = select(2, assert(src:find("    if t1 < 1 then PenUp() end\nend\n", s, true)))
    local pieces = {}
    local lines = { Line = function(_, pts, n) local p = {} for i = 1, n do p[i] = pts[i] end pieces[#pieces + 1] = p end }
    local canvas = { GetWidth = function() return 1000 end, GetHeight = function() return 800 end }
    local env = setmetatable({
        ns = {}, Preview = {}, lines = lines, mmax = math.max, mmin = math.min,
        Canvas = function() return canvas end,
        C_Map = {}, CreateVector2D = function(x, y) return { x = x, y = y } end,
    }, { __index = _G })
    local pen, PenTo, PenUp, Pen, OnCanvas = assert(load(src:sub(s, e)
        .. "\nreturn pen, PenTo, PenUp, Pen, OnCanvas", "=Preview.lua pen", "t", env))()
    pen.cw, pen.ch, pen.n = 1000, 800, 0
    return pen, PenTo, PenUp, Pen, OnCanvas, pieces
end

-- A map addon draws a world around the map underneath (Open Map, a player's
-- report 2026-12-02): where the view shows past the map's edge, the route
-- runs on there instead of stopping at it. On the game's own map the cut stays.
function tests.whereTheViewShowsPastTheMap_theLineRunsOn()
    for _, past in ipairs({ false, true }) do
        local pen, PenTo, PenUp, Pen, OnCanvas, pieces = LoadPen()
        pen.past = past
        Pen({ 1, 1, 1 }, 1, 0)
        PenTo(0.5, 0.5)
        PenTo(1.5, 0.5)
        PenUp(true)
        H.assertEq(#pieces, 1)
        H.assertEq(pieces[1][3], past and 1500 or 1000, past and "on past the edge" or "cut at the edge")
        local spot = OnCanvas({ m = 1411, x = 1.2, y = 0.5 }, 1411)
        if past then
            H.assertEq(spot and spot[1], 1200, "a step's end past the edge is marked")
        else
            H.assertNil(spot, "off the map: no mark")
        end
    end
    local f = assert(io.open(H.Path("Preview.lua"), "rb"))
    local src = f:read("*a")
    f:close()
    -- Asked of EasyFind, the answer kept while the same map shows (a view on
    -- the edge flipped it each few frames, 2026-12-09: test_map_view_past).
    H.assertTrue(src:find("pen.past = Preview.ViewPast(mapID)", 1, true) ~= nil
        and src:find("ns.MapViewPast and ns.MapViewPast()", 1, true) ~= nil, "asked of EasyFind, kept")
    H.assertTrue(src:find("drawn.past == pen.past", 1, true) ~= nil, "a change of it draws again")
end

-- A city map's rectangle reaches past its walls (Undercity's over the
-- Ruins' surroundings, 2026-11-02): a walk through the zone outside is
-- not drawn on the city's map, only on its own zone's and the maps above.
function tests.aWalkOutsideACityIsNotDrawnOnItsMap()
    local env = H.newEnv()
    local ns = H.newNs(env)
    env.EasyFind._ns = ns
    ns.GPS = { IsCity = function(m) return m == 1458 end }
    H.loadModule("Preview.lua", env, ns)
    local DrawsOn = ns.GPSPreview._DrawsOn
    local piece = { kind = "travel", walkZone = 1420, enter = 1458 }
    H.assertFalse(DrawsOn(piece, 1458), "a walk through Tirisfal, not on Undercity's map")
    H.assertTrue(DrawsOn(piece, 1420), "on its own zone's")
    H.assertTrue(DrawsOn(piece, 1415), "and on the continent's")
    H.assertTrue(DrawsOn({ kind = "travel", walkZone = 1458 }, 1458), "a walk inside the city on its map")
    H.assertTrue(DrawsOn({ kind = "travel" }, 1458), "a walk not split yet, wherever it falls")
end

-- The ship's rigging was lost at the symbol sizes (2026-10-28): the
-- cargo ship glyph is drawn half again as big, the other symbols as is.
function tests.theShipSymbolIsDrawnBigger()
    local f = assert(io.open(H.Path("Preview.lua"), "rb"))
    local src = f:read("*a")
    f:close()
    H.assertTrue(src:find('local SYMBOL_SCALE = { %["atlas:Ships%-CargoShip%-Map"%] = 1%.5 }') ~= nil
        or src:find('local SYMBOL_SCALE = { %["atlas:Ships_CargoShip%-Map"%] = 1%.5 }') ~= nil, "the ship at 1.5")
    H.assertTrue(src:find("size = size %* %(SYMBOL_SCALE%[symbol%] or 1%)%s+t:ClearAllPoints%(%)%s+t:SetSize%(size, size%)") ~= nil,
        "applied to every symbol size")
    local cat = assert(io.open(H.Path("MapSearch/Categories.lua"), "rb")):read("*a")
    H.assertTrue(cat:find('boat = "atlas:Ships_CargoShip%-Map"') ~= nil, "the boat is that glyph on every client")
end

local pass, fail, failures = H.runSuite("GPSPreview", tests)
return { pass = pass, fail = fail, failures = failures }
