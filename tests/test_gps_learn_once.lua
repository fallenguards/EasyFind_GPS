-- A flight master is learned once on a trip. Booty Bay to Loch Modan with
-- three stops added (Grom'gol, Flame Crest, Kargath) learned them 3, 2
-- and 3 times: each leg took its own learning stops, the trip's stops
-- among them, and never knew what the legs before it learned (Forever,
-- 2026-12-02).
local H = require("Harness")
local Inflate = require("Inflate")

local tests = {}

local RECTS = {
    [1432] = { -6327.08, -4752.08, -4487.5, -1993.75 },   -- Loch Modan
}

-- A character's recorded flights: Kalimdor's, Booty Bay's and Hammerfall's,
-- none of the three stops.
local KNOWN = { 77, 13, 55, 22, 30, 40, 17, 18, 10, 25, 11, 80, 23, 58 }
local GROMGOL, FLAME_CREST, KARGATH = 20, 70, 21

local function Load()
    local env = H.newEnv()
    local ns = H.newNs(env)
    env.EasyFind._ns = ns
    ns.Caps = { forever = true }
    env.C_EncodingUtil = { DecodeBase64 = Inflate.DecodeBase64, DecompressString = function(s) return Inflate.Raw(s) end }
    env.GetSubZoneText = function() return "" end
    env.GetZoneText = function() return "" end
    env.GetLocale = function() return "enUS" end
    env.UnitFactionGroup = function() return "Horde" end
    for _, f in ipairs({ "Walk_EasternKingdoms.lua", "Floors.lua", "Nav.lua" }) do H.loadModule(f, env, ns) end
    ns.GPS = { PlayerWorldPos = function() return nil end }
    for _, f in ipairs({ "Locales/enUS.lua", "Data_Forever.lua", "Route.lua" }) do H.loadModule(f, env, ns) end
    env.CreateVector2D = function(x, y) return { x = x, y = y, GetXY = function(v) return v.x, v.y end } end
    -- A flight master's spot by its own map place.
    env.C_Map = {
        GetWorldPosFromMapPos = function(m, v)
            local r = RECTS[m]
            if r then return 0, env.CreateVector2D(r[3] - v.y * (r[3] - r[1]), r[4] - v.x * (r[4] - r[2])) end
            for _, n in pairs(ns.GPSData.nodes) do
                if n.m == m and math.abs(n.x - v.x) < 0.001 and math.abs(n.y - v.y) < 0.001 then
                    return n.ci, env.CreateVector2D(n.wx, n.wy)
                end
            end
            return nil
        end,
        GetMapInfo = function(m) return { name = "Map " .. m } end,
    }
    local known = {}
    for _, id in ipairs(KNOWN) do known[id] = true end
    ns.GPSRoute.recordedKnown = known
    return ns, known
end

local function Via(ns, ids)
    local out = {}
    for _, id in ipairs(ids) do
        local n = ns.GPSData.nodes[id]
        out[#out + 1] = { id = id, name = n.n, p = { m = n.m, x = n.x, y = n.y, ci = n.ci, wx = n.wx, wy = n.wy } }
    end
    return out
end

-- From Booty Bay to the Carved Figurine in Loch Modan, as an added stop
-- plans it (GPS:AddStop: advice on, learning on the way on).
local function Plan(ns, known, via)
    return ns.GPSRoute:Build({ name = "Eagle's Fist: pickup", mapID = 1432, x = 0.49421, y = 0.12917 }, {
        data = ns.GPSData, start = { ci = 0, wx = -14398, wy = 414, m = 1434, x = 0.27, y = 0.77 },
        faction = "Horde", canFly = false, groundSpeed = 7, known = known, autoLearn = true,
        owns = function() return false end, cooldown = function() return 0 end,
        avoid = { hearth = true }, via = via,
    })
end

local function Learned(steps)
    local times = {}
    for _, s in ipairs(steps or {}) do
        if s.nodeID and (s.kind == "learn" or s.learn) then times[s.nodeID] = (times[s.nodeID] or 0) + 1 end
    end
    return times
end

function tests.threeAddedStops_eachLearnedOnce()
    local ns, known = Load()
    local steps = Plan(ns, known, Via(ns, { GROMGOL, FLAME_CREST, KARGATH }))
    H.assertTrue(steps ~= nil, "a way with the three stops")
    local times = Learned(steps)
    for _, id in ipairs({ GROMGOL, FLAME_CREST, KARGATH }) do H.assertEq(times[id], 1, "stop " .. id) end
    for id, n in pairs(times) do H.assertEq(n, 1, "flight master " .. id .. " learned " .. n .. " times") end
end

-- The leg to a stop would take the stop itself as a free learning stop.
function tests.oneAddedStop_isLearnedOnce()
    local ns, known = Load()
    local times = Learned(Plan(ns, known, Via(ns, { GROMGOL })))
    H.assertEq(times[GROMGOL], 1)
end

local pass, fail, failures = H.runSuite("GPSLearnOnce", tests)
return { pass = pass, fail = fail, failures = failures }
