-- The release route set (2026-12-09: "standard gps checks (like specific
-- routes we run and benchmark every time)"): fixed routes between flight
-- nodes on each client's own data, planned with every flight known and with
-- none. Per route: whether it planned, its total time, its steps and the
-- planning time (best of ROUNDS, the walk caches reset each time). Run on
-- two checkouts and compare (EasyFind dev/tools/prerelease.py).
-- The world set besides: one flight point in WORLD_EVERY of each faction as
-- a start, WORLD_OFF yards off it, to one far down the list, under every
-- setting, planned once and not timed.
--   lua <checkout>/tests/route_bench.lua <checkout> [rounds] [client] [share n] [of m]
-- One tab-separated line a route: client, case, setting, ok, total s, ms, steps.
local ROOT = assert(arg[1], "checkout path")
local ROUNDS = tonumber(arg[2]) or 3
local ONLY, SHARE, OF = arg[3], tonumber(arg[4]) or 1, tonumber(arg[5]) or 1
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

-- What a route is planned under. set: the ones the fixed cases run under
-- too, the rest the world set's alone.
local SETTINGS = {
    { name = "flights", flights = true, set = true },
    { name = "no flights", set = true },
    { name = "roads", flights = true, avoid = { offroad = true }, set = true },
    { name = "roads, no flights", avoid = { offroad = true }, set = true },
    { name = "no ships", flights = true, avoid = { boat = true, zeppelin = true } },
    { name = "no jumps", avoid = { jumps = true } },
    { name = "any drop", dropLimit = math.huge },
}
local WORLD_EVERY, WORLD_OFF = 7, 250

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

local function Plan(env, ns, case, setting)
    local nodes = ns.GPSData.nodes
    local function At(p) return type(p) == "table" and p or nodes[p] end
    local from, to = At(case[2]), At(case[3])
    if not (from and to) then return nil end
    -- The walk caches start empty, as a new route's would.
    H.loadModule("Nav.lua", env, ns)
    local s = os.clock()
    local steps, total = ns.GPSRoute:Build({ name = to.n, mapID = to.m, x = to.x, y = to.y },
        { data = ns.GPSData, start = { ci = from.ci, wx = from.wx, wy = from.wy, m = from.m, x = from.x, y = from.y },
          faction = case[4], canFly = false, groundSpeed = 7, known = not setting.flights and {} or false, advise = false,
          avoid = setting.avoid, dropLimit = setting.dropLimit,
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

local function WorldCases(data)
    local out = {}
    for _, faction in ipairs({ "Horde", "Alliance" }) do
        local ids = {}
        for id, n in pairs(data.nodes or {}) do
            if n.wx and not (n.n or ""):find("^Generic") and (n.ci == 0 or n.ci == 1) and (not n.faction or n.faction == faction or n.faction == "Neutral") then
                ids[#ids + 1] = id
            end
        end
        table.sort(ids)
        for i = 1, #ids, WORLD_EVERY do
            local a, b = data.nodes[ids[i]], data.nodes[ids[(i + math.floor(#ids * 0.4)) % #ids + 1]]
            local turn = i * 2.4
            local start = { n = a.n, m = a.m, x = a.x, y = a.y, ci = a.ci,
                            wx = a.wx + WORLD_OFF * math.cos(turn), wy = a.wy + WORLD_OFF * math.sin(turn) }
            out[#out + 1] = { ("near %s > %s (%s)"):format(a.n, b.n, faction), start, b, faction, world = true }
        end
    end
    return out
end

for _, client in ipairs(CLIENTS) do
    if Exists(client.data) and (not ONLY or ONLY == client.name) then
        local env, ns = Engine(client)
        local cases = {}
        for _, case in ipairs(CASES) do cases[#cases + 1] = case end
        for _, case in ipairs(client.cases or {}) do cases[#cases + 1] = case end
        for _, case in ipairs(WorldCases(ns.GPSData)) do cases[#cases + 1] = case end
        for i, case in ipairs(cases) do
            for _, setting in ipairs(SETTINGS) do
                if i % OF == SHARE % OF and (case.world or setting.set) then
                    -- Once warm (the grids decoded), then timed.
                    local ok, steps, total = pcall(Plan, env, ns, case, setting)
                    local best = math.huge
                    if ok and steps and not case.world then
                        for _ = 1, ROUNDS do
                            local _, _, ms = Plan(env, ns, case, setting)
                            if ms and ms < best then best = ms end
                        end
                    end
                    print(table.concat({ client.name, case[1], setting.name,
                        (ok and steps) and "ok" or ("FAIL " .. (ok and "no route" or tostring(steps):gsub("[\t\n]", " "))),
                        string.format("%.1f", ok and total or -1), string.format("%.1f", best < math.huge and best or -1),
                        ok and Steps(steps) or "" }, "\t"))
                end
            end
        end
    end
end
