-- Walks from all round every fixed spot (docks, flight masters, portals)
-- of a client's continent, under each setting that changes how walks are
-- chosen. Needs no earlier version to compare with:
--   back   a drawn walk goes back over its own ground
--   baked  its cost differs from the one searched without the baked tables
--   bound  the planner's least for it is more than it costs
--   none   a walk found only with, or only without, those tables
--   lua <checkout>/tests/walk_sweep.lua <checkout> <client> <continent> [share n] [of m]
-- One tab-separated line a finding, then a "sweep" line of totals.
local ROOT, CLIENT, CI = assert(arg[1], "checkout path"), assert(arg[2], "client"), assert(tonumber(arg[3]), "continent")
local SHARE, OF = tonumber(arg[4]) or 1, tonumber(arg[5]) or 1
package.path = ROOT .. "/tests/?.lua;" .. package.path
local H = require("Harness")
local Inflate = require("Inflate")

local SUFFIX = { forever = "", retail = "", era = "_Era", tbc = "_TBC", mists = "_Mists" }
local LAND = { [0] = "EasternKingdoms", [1] = "Kalimdor", [530] = "Outland", [571] = "Northrend", [870] = "Pandaria" }
local RINGS, DIRECTIONS = { 150, 400 }, 6     -- yards from the spot
local BACK_BESIDE, BACK_YARDS, SAMPLE = 6, 40, 4
local COST_SLACK, COST_SHARE = 12, 0.03       -- the tables hold sixteenths, their ends a cell

local BOUND_SLACK = 2

local SETTINGS = {
    { name = "default" },
    { name = "roads", roads = true },
    { name = "danger", danger = true },
    { name = "roads and danger", roads = true, danger = true },
    { name = "survived drop", survived = true },
    { name = "any drop", drop = math.huge },
}

local cache = {}
local function Engine()
    local env = H.newEnv()
    local ns = H.newNs(env)
    env.EasyFind._ns = ns
    ns.Caps = { [CLIENT] = true }
    env.C_EncodingUtil = {
        DecodeBase64 = Inflate.DecodeBase64,
        DecompressString = function(s)
            local hit = cache[s]
            if not hit then hit = Inflate.Raw(s) cache[s] = hit end
            return hit
        end,
    }
    env.GetTime = function() return 0 end
    H.loadModule("Walk_" .. assert(LAND[CI], "a continent with a grid") .. SUFFIX[CLIENT] .. ".lua", env, ns)
    H.loadModule("Nav.lua", env, ns)
    return ns.GPSNav, ns.GPSNavData[CI]
end

-- Every other quarter of each spot's tile weighs, as creatures' ground does.
local function DangerSet(Nav, data)
    local set = {}
    for k in pairs(data.spots) do
        local x, y = k:match("^(-?%d+):(-?%d+)$")
        local key = Nav.TileOf(tonumber(x), tonumber(y))
        local tx, ty = math.floor(key / 64), key % 64
        for qx = 0, 3 do
            for qy = 0, 3 do
                if (qx + qy) % 2 == 0 then set[(tx * 4 + 3 - qy) * 256 + ty * 4 + 3 - qx] = 5 end
            end
        end
    end
    return { [CI] = set }
end

local function Points(pts)
    local xs, ys, n, left = { pts[1] }, { pts[2] }, 1, SAMPLE
    for v = 3, #pts - 1, 2 do
        local ax, ay, bx, by = pts[v - 2], pts[v - 1], pts[v], pts[v + 1]
        local len, d = math.sqrt((bx - ax) ^ 2 + (by - ay) ^ 2), left
        while d <= len do
            n = n + 1
            xs[n], ys[n] = ax + (bx - ax) * d / len, ay + (by - ay) * d / len
            d = d + SAMPLE
        end
        left = d - len
    end
    return xs, ys, n
end

-- Yards of a walk run the opposite way beside ground it already took.
local function BackYards(pts)
    local xs, ys, n = Points(pts)
    local back = 0
    for i = 2, n do
        local ux, uy = xs[i] - xs[i - 1], ys[i] - ys[i - 1]
        for j = 2, i - 3 do
            if (xs[i] - xs[j]) ^ 2 + (ys[i] - ys[j]) ^ 2 <= BACK_BESIDE * BACK_BESIDE
                and ux * (xs[j] - xs[j - 1]) + uy * (ys[j] - ys[j - 1]) < -0.8 * SAMPLE * SAMPLE then
                back = back + SAMPLE
                break
            end
        end
    end
    return back
end

local Nav, data = Engine()
local Plain, plainData = Engine()
for name in pairs(plainData) do
    if name:find("^spots") or name:find("^near") or name:find("^roadSpots") or name:find("^roadNear") then plainData[name] = nil end
end

local spots = {}
for k in pairs(data.spots or {}) do spots[#spots + 1] = k end
table.sort(spots)

local walked, found = 0, { back = 0, baked = 0, bound = 0, none = 0 }
local function Say(kind, setting, a, b, detail)
    found[kind] = found[kind] + 1
    print(table.concat({ kind, CLIENT, CI, setting, string.format("%.0f,%.0f", a[1], a[2]), string.format("%.0f,%.0f", b[1], b[2]),
        detail }, "\t"))
end

local danger = DangerSet(Nav, data)
for _, set in ipairs(SETTINGS) do
    for _, N in ipairs({ Nav, Plain }) do
        N.SetRoads(set.roads and N.HasRoads(CI))
        N.SetDanger(set.danger and danger or nil)
        N.SetDropLimit(set.survived and select(2, N.DropHeights(CI)) or set.drop)
    end
    for i, k in ipairs(spots) do
        if i % OF == SHARE % OF then
            local x, y = k:match("^(-?%d+):(-?%d+)$")
            local b = { tonumber(x), tonumber(y) }
            for r, yards in ipairs(RINGS) do
                for d = 1, DIRECTIONS do
                    local turn = (d + r / 2) / DIRECTIONS * 2 * math.pi
                    local a = { b[1] + yards * math.cos(turn), b[2] + yards * math.sin(turn) }
                    local cost = Nav.Walk(CI, a[1], a[2], b[1], b[2])
                    local plain = Plain.Walk(CI, a[1], a[2], b[1], b[2])
                    if cost or plain then
                        walked = walked + 1
                        if not (cost and plain) then
                            Say("none", set.name, a, b, cost and "tables only" or "search only")
                        elseif math.abs(cost - plain) > COST_SLACK + COST_SHARE * plain then
                            Say("baked", set.name, a, b, string.format("%.0f, searched %.0f", cost, plain))
                        end
                        local least = cost and Nav.Bound(CI, a[1], a[2], b[1], b[2])
                        if least and least > cost + BOUND_SLACK then
                            Say("bound", set.name, a, b, string.format("%.0f, at least %.0f", cost, least))
                        end
                        local pts = cost and Nav.Path(CI, a[1], a[2], b[1], b[2])
                        local back = pts and BackYards(pts) or 0
                        if back >= BACK_YARDS then Say("back", set.name, a, b, string.format("%.0f yd", back)) end
                    end
                end
            end
        end
    end
end
print(string.format("sweep\t%s\t%d\t%d spots\t%d walks\t%d back\t%d baked\t%d bound\t%d none", CLIENT, CI, #spots, walked,
    found.back, found.baked, found.bound, found.none))
