-- The release route set (2026-12-09: "standard gps checks (like specific
-- routes we run and benchmark every time)"): fixed routes between flight
-- nodes on each client's own data, planned with every flight known and with
-- none. Per route: whether it planned, its total time, its steps and the
-- planning time (best of ROUNDS, the walk caches reset each time). Run on
-- two checkouts and compare (EasyFind dev/tools/prerelease.py).
--   lua <checkout>/tests/route_bench.lua <checkout> [rounds]
-- One tab-separated line a route: client, case, flights, ok, total s, ms, steps.
local ROOT = assert(arg[1], "checkout path")
local ROUNDS = tonumber(arg[2]) or 3
package.path = ROOT .. "/tests/?.lua;" .. package.path
local H = require("Harness")
local Inflate = require("Inflate")

-- Node ids are the same in every client's data; retail adds its own below.
local CASES = {
    { "Orgrimmar > Thunder Bluff", 23, 22, "Horde" },
    { "Orgrimmar > Undercity", 23, 11, "Horde" },
    { "Orgrimmar > Grom'gol", 23, 20, "Horde" },
    { "Crossroads > Splintertree Post", 25, 61, "Horde" },
    { "Grom'gol > Booty Bay", 20, 18, "Horde" },
    { "Undercity > Tarren Mill", 11, 13, "Horde" },
    { "Thunder Bluff > Ratchet", 22, 80, "Horde" },
    { "Ratchet > Booty Bay", 80, 18, "Horde" },
    { "Stormwind > Ironforge", 2, 6, "Alliance" },
    { "Ironforge > Menethil Harbor", 6, 7, "Alliance" },
    { "Menethil Harbor > Theramore", 7, 32, "Alliance" },
    { "Auberdine > Astranaar", 26, 28, "Alliance" },
    { "Stormwind > Auberdine", 2, 26, "Alliance" },
    { "Southshore > Menethil Harbor", 14, 7, "Alliance" },
    { "Theramore > Ratchet", 32, 80, "Alliance" },
    { "Stormwind > Booty Bay", 2, 19, "Alliance" },
}

-- Retail's own (Midnight): a zone reached only by portal has no flight point
-- in the data, so its end is a map spot.
local VOIDSTORM = { n = "Locus Point, Voidstorm", m = 2405, x = 0.4227, y = 0.7372, ci = 2771, wx = 657, wy = 504 }
local HARANDAR = { n = "Har'kuai, Harandar", m = 2413, x = 0.6461, y = 0.2314, ci = 2694, wx = 1359, wy = -1314 }
local RETAIL_CASES = {
    { "Silvermoon > Voidstorm", 3131, VOIDSTORM, "Horde" },
    { "Silvermoon > Harandar", 3131, HARANDAR, "Alliance" },
    { "Orgrimmar > Voidstorm", 23, VOIDSTORM, "Horde" },
    { "Stormwind > Harandar", 2, HARANDAR, "Alliance" },
    { "Stormwind > Silvermoon", 2, 3131, "Alliance" },
    { "Orgrimmar > Zul'Aman", 23, 3127, "Horde" },
}

local CLIENTS = {
    { name = "retail", caps = "retail", data = "Data.lua", cases = RETAIL_CASES,
      files = { "Walk_EasternKingdoms.lua", "Walk_Kalimdor.lua", "Buildings.lua", "Portals_Client.lua" } },
    { name = "forever", caps = "forever", data = "Data_Forever.lua",
      files = { "Walk_EasternKingdoms.lua", "Walk_Kalimdor.lua", "Floors_Forever.lua" } },
    { name = "era", caps = "era", data = "Data_Era.lua",
      files = { "Walk_EasternKingdoms_Era.lua", "Walk_Kalimdor_Era.lua", "Floors_Era.lua" } },
    { name = "tbc", caps = "tbc", data = "Data_TBC.lua",
      files = { "Walk_EasternKingdoms_TBC.lua", "Walk_Kalimdor_TBC.lua", "Floors_TBC.lua" } },
    { name = "mists", caps = "mists", data = "Data_Mists.lua",
      files = { "Walk_EasternKingdoms_Mists.lua", "Walk_Kalimdor_Mists.lua" } },
}

local function Exists(file)
    local f = io.open(ROOT .. "/" .. file, "rb")
    if f then f:close() end
    return f ~= nil
end

local function Engine(client)
    local env = H.newEnv()
    local ns = H.newNs(env)
    env.EasyFind._ns = ns
    ns.Caps = { [client.caps] = true }
    local cache = {}
    env.C_EncodingUtil = {
        DecodeBase64 = Inflate.DecodeBase64,
        DecompressString = function(s)
            local hit = cache[s]
            if not hit then hit = Inflate.Raw(s) cache[s] = hit end
            return hit
        end,
    }
    env.GetSubZoneText = function() return "" end
    env.GetZoneText = function() return "" end
    env.GetLocale = function() return "enUS" end
    env.GetTime = function() return 0 end
    env.CreateVector2D = function(x, y) return { x = x, y = y, GetXY = function(v) return v.x, v.y end } end
    -- A node's map spot is its world spot.
    local spots = {}
    env.C_Map = {
        GetWorldPosFromMapPos = function(m, v)
            local s = spots[m .. ":" .. v.x .. ":" .. v.y]
            if s then return s.ci, env.CreateVector2D(s.wx, s.wy) end
        end,
        GetMapInfo = function(m) return { name = "Map " .. m } end,
        GetBestMapForUnit = function() return nil end,
    }
    ns.GPS = { PlayerWorldPos = function() return nil end }
    local files = { "Locales/enUS.lua", client.data }
    for _, f in ipairs(client.files) do files[#files + 1] = f end
    for _, f in ipairs({ "Floors.lua", "Nav.lua", "Jumps.lua", "Route.lua", "Boats.lua" }) do files[#files + 1] = f end
    for _, f in ipairs(files) do
        if Exists(f) then H.loadModule(f, env, ns) end
    end
    local function Spot(s) spots[s.m .. ":" .. s.x .. ":" .. s.y] = s end
    for _, node in pairs(ns.GPSData and ns.GPSData.nodes or {}) do Spot(node) end
    for _, e in ipairs(ns.GPSData and ns.GPSData.edges or {}) do
        if e.from and e.from.m then Spot(e.from) end
        if e.to and e.to.m then Spot(e.to) end
    end
    Spot(VOIDSTORM)
    Spot(HARANDAR)
    return env, ns
end

local function Plan(env, ns, case, flights)
    local nodes = ns.GPSData.nodes
    local function At(p) return type(p) == "table" and p or nodes[p] end
    local from, to = At(case[2]), At(case[3])
    if not (from and to) then return nil end
    -- The walk caches start empty, as a new route's would.
    H.loadModule("Nav.lua", env, ns)
    local s = os.clock()
    local steps, total = ns.GPSRoute:Build({ name = to.n, mapID = to.m, x = to.x, y = to.y },
        { data = ns.GPSData, start = { ci = from.ci, wx = from.wx, wy = from.wy, m = from.m, x = from.x, y = from.y },
          faction = case[4], canFly = false, groundSpeed = 7, known = not flights and {} or false, advise = false,
          owns = function() return false end, cooldown = function() return 0 end, hasMarker = function() return nil end })
    return steps, total, (os.clock() - s) * 1000
end

local function Steps(steps)
    local out = {}
    for i, s in ipairs(steps or {}) do
        local a = s.arrive or s.go or {}
        out[i] = string.format("%s>%s,%s", s.kind or "?", a.wx and math.floor(a.wx) or "?", a.wy and math.floor(a.wy) or "?")
    end
    return table.concat(out, " ")
end

for _, client in ipairs(CLIENTS) do
    if Exists(client.data) then
        local env, ns = Engine(client)
        local cases = {}
        for _, case in ipairs(CASES) do cases[#cases + 1] = case end
        for _, case in ipairs(client.cases or {}) do cases[#cases + 1] = case end
        for _, case in ipairs(cases) do
            for _, flights in ipairs({ true, false }) do
                local ok, steps, total = pcall(Plan, env, ns, case, flights)   -- warm: the grids decoded once
                local best = math.huge
                if ok and steps then
                    for _ = 1, ROUNDS do
                        local _, _, ms = Plan(env, ns, case, flights)
                        if ms and ms < best then best = ms end
                    end
                end
                print(table.concat({ client.name, case[1], flights and "flights" or "no flights",
                    (ok and steps) and "ok" or ("FAIL " .. (ok and "no route" or tostring(steps):gsub("[\t\n]", " "))),
                    string.format("%.1f", total or -1), string.format("%.1f", best < math.huge and best or -1),
                    ok and Steps(steps) or "" }, "\t"))
            end
        end
    end
end
