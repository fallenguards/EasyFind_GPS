-- A plan gives the frame back while it reads this character's mounts and
-- flights and lays out the crossings and teleports.
local H = require("Harness")

local MOUNTS, MAPS, EDGES, TELEPORTS = 900, 24, 64, 64

local function P(m, x, y)
    return { m = m, x = x, y = y, ci = 1, wx = x * 10000, wy = y * 10000 }
end

local function Data()
    local data = { speeds = { run = 7, mount = 14, fly = 30, taxi = 32 }, nodes = {}, legs = {}, edges = {}, abilities = {} }
    for m = 1, MAPS do
        data.nodes[m] = { n = "Stop " .. m, m = m, x = m / 100, y = 0.1, ci = 1, wx = m * 100, wy = 1000 }
        if m > 1 then data.legs[#data.legs + 1] = { m - 1, m, 100 } end
    end
    for i = 1, EDGES do
        data.edges[i] = { kind = "portal", n = "Portal " .. i, poi = true, from = P(i, 0.2, 0.2), to = P(i, 0.6, 0.6), sec = 10 }
    end
    for i = 1, TELEPORTS do
        data.abilities[i] = { id = i, n = "Teleport " .. i, cast = 10, to = P(1, 0.9, 0.9) }
    end
    return data
end

-- pause: what the walking grid's Pause does; calls: the client's answers
-- asked for since the last one, most the highest count.
local function Engine(pause)
    local env = H.newEnv()
    local ns = H.newNs(env)
    env.EasyFind._ns = ns
    local seen = { calls = 0, most = 0 }
    local function Asked(...)
        seen.calls = seen.calls + 1
        if seen.calls > seen.most then seen.most = seen.calls end
        return ...
    end
    env.CreateVector2D = function(x, y) return { x = x, y = y, GetXY = function(v) return v.x, v.y end } end
    env.GetTime = function() return 0 end
    env.C_Map = {
        GetMapInfo = function(m) return { name = "Map " .. m } end,
        GetBestMapForUnit = function() return nil end,
        GetWorldPosFromMapPos = function(_, v) return 1, env.CreateVector2D(v.x * 10000, v.y * 10000) end,
    }
    env.C_TaxiMap = { GetTaxiNodesForMap = function(m) return Asked({ { nodeID = m, name = "Stop " .. m } }) end }
    env.C_AreaPoiInfo = {
        GetAreaPOIForMap = function(m) return Asked({ m }) end,
        GetAreaPOIInfo = function(_, id) return Asked({ name = "Portal " .. id }) end,
    }
    local ids = {}
    for i = 1, MOUNTS do ids[i] = i end
    env.C_MountJournal = {
        GetMountIDs = function() return ids end,
        GetMountInfoByID = function(id) return Asked("Mount", id, 0, false, true, 0, false, false, nil, false, id == MOUNTS) end,
        GetMountInfoExtraByID = function(id) return Asked(id, "", "", false, 430) end,
    }
    env.IsPlayerSpell = function(id) return Asked(id == 34090) end
    env.IsFlyableArea = function() return true end
    ns.GPSNav = pause and { Ensure = function() return nil end, Pause = function()
        seen.calls = 0
        pause()
    end } or nil
    H.loadModule("Route.lua", env, ns)
    return ns.GPSRoute, seen
end

local function Plan(Route)
    local a = P(1, 0.01, 0.1)
    return Route:Build({ name = "End", mapID = 1, x = 0.6, y = 0.6 },
        { data = Data(), start = a, faction = "Alliance", advise = false })
end

local function Line(steps)
    local out = {}
    for i, s in ipairs(steps or {}) do out[i] = tostring(s.kind) .. ":" .. tostring(s.name) end
    return table.concat(out, " ")
end

local tests = {}

function tests.aPlan_asksTheClientLittleBetweenPauses()
    local Route, seen = Engine(function() end)
    H.assertNotNil(Plan(Route), "a route")
    H.assertTrue(seen.most <= 40, "at most " .. seen.most .. " answers in one go")
end

function tests.aPausedPlan_isTheSameRoute()
    local whole, total = Plan((Engine()))
    local Route = Engine(coroutine.yield)
    local co = coroutine.create(function() return Plan(Route) end)
    local slices, last = 0
    repeat
        last = { coroutine.resume(co) }
        H.assertTrue(last[1], tostring(last[2]))
        slices = slices + 1
    until coroutine.status(co) == "dead"
    local steps, sum = last[2], last[3]
    H.assertTrue(slices > 60, "in slices: " .. slices)
    H.assertEq(Line(steps), Line(whole))
    H.assertEq(sum, total)
end

-- The mounts half read when the plan paused: another caller reads them whole.
function tests.anotherCallerMidway_getsEveryMount()
    local armed
    local Route = Engine(function() if armed then coroutine.yield() end end)
    armed = true
    local co = coroutine.create(function() return Route.Riding(Data()) end)
    H.assertTrue(coroutine.resume(co))
    H.assertEq(coroutine.status(co), "suspended")
    armed = false
    local ground, fly = Route.Riding(Data())
    H.assertTrue(math.abs(ground - 11.2) < 0.001, "the last mount in the list is the one owned: " .. ground)
    H.assertNotNil(fly, "and it flies")
end

local pass, fail, failures = H.runSuite("GPSPlanSlices", tests)
return { pass = pass, fail = fail, failures = failures }
