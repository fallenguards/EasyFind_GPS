-- Voidstorm and Harandar, reached only by portal (a player on Discord,
-- 2026-12-15: "can't seem to make routes to places you can only reach with a
-- portal ... like Voidstorm and Harandar"): their portals come from the
-- client's tables (Portals_Client.lua, tools/client_portals.py), each taken
-- once the quest its pin's condition asks for is done: the pins are not
-- asked, Silvermoon's map lists only "Portal Room" from afar (2026-12-15).
local H = require("Harness")

local function Portals()
    local env = H.newEnv()
    local ns = H.newNs(env)
    env.EasyFind._ns = ns
    ns.Caps = {}
    ns.GPSData = { edges = {} }
    H.loadModule("Portals_Client.lua", env, ns)
    return ns.GPSData.edges
end

local tests = {}

function tests.everyZone_reachesTheOthers_theCampaignsPortalsByTheirQuests()
    local edges = Portals()
    H.assertEq(#edges, 5)
    local SILVERMOON, VOIDSTORM, HARANDAR = 0, 2771, 2694
    local reach, gated = {}, 0
    for _, e in ipairs(edges) do
        H.assertEq(e.kind, "portal")
        H.assertNil(e.poi, e.n .. ": no pin asked")
        for _, s in ipairs({ e.from, e.to }) do
            H.assertTrue(s.x > 0 and s.x < 1 and s.y > 0 and s.y < 1, e.n .. ": a spot on its map")
            H.assertTrue(s.ci == SILVERMOON or s.ci == VOIDSTORM or s.ci == HARANDAR, e.n .. ": a known continent")
        end
        if e.from.ci == SILVERMOON then
            H.assertTrue(e.req and e.req.anyQuest and #e.req.anyQuest > 0, e.n .. ": opened by a quest")
        end
        if e.req then gated = gated + 1 end
        reach[e.from.ci] = reach[e.from.ci] or {}
        reach[e.from.ci][e.to.ci] = true
    end
    H.assertEq(gated, 4, "every portal but Voidstorm's to Harandar waits for a quest")
    H.assertTrue(reach[SILVERMOON][VOIDSTORM] and reach[SILVERMOON][HARANDAR], "Silvermoon to both")
    H.assertTrue(reach[VOIDSTORM][SILVERMOON] and reach[VOIDSTORM][HARANDAR], "Voidstorm to both")
    H.assertTrue(reach[HARANDAR][VOIDSTORM], "Harandar out through Voidstorm")
end

function tests.aPortal_isTakenOnceItsQuestIsDone()
    local env = H.newEnv()
    local ns = H.newNs(env)
    env.EasyFind._ns = ns
    env.GetTime = function() return 0 end
    env.CreateVector2D = function(x, y) return { x = x, y = y, GetXY = function(v) return v.x, v.y end } end
    env.C_Map = {
        GetMapInfo = function(m) return { name = "Map " .. tostring(m) } end,
        GetBestMapForUnit = function() return nil end,
        GetWorldPosFromMapPos = function(m, v)
            return (m == 2) and 2 or 1, env.CreateVector2D(v.x * 10000, v.y * 10000)
        end,
    }
    local done = {}
    env.C_QuestLog = { IsQuestFlaggedCompleted = function(q) return done[q] == true end }
    H.loadModule("Route.lua", env, ns)
    local Route = ns.GPSRoute
    local d = {
        speeds = { run = 7, mount = 10, fly = 20, taxi = 40 }, nodes = {}, legs = {}, abilities = {},
        edges = { { kind = "portal", n = "Portal to Voidstorm", sec = 14, req = { anyQuest = { 86549, 90806 } },
                    from = { m = 1, x = 0.5, y = 0.5, ci = 1, wx = 5000, wy = 5000 },
                    to = { m = 2, x = 0.5, y = 0.5, ci = 2, wx = 5000, wy = 5000 } } },
    }
    local function Plan()
        return Route:Build({ name = "Over there", mapID = 2, x = 0.5, y = 0.6 },
            { data = d, start = { m = 1, x = 0.1, y = 0.1, ci = 1, wx = 1000, wy = 1000 }, faction = "Alliance",
              canFly = false, groundSpeed = 10, owns = function() return false end, cooldown = function() return 0 end })
    end
    H.assertNil(Plan(), "neither quest done: no way across")
    done[90806] = true
    local steps = Plan()
    H.assertNotNil(steps, "one of them done: the portal")
    H.assertEq(steps[2] and steps[2].kind, "portal")
end

local pass, fail, failures = H.runSuite("GPSClientPortals", tests)
return { pass = pass, fail = fail, failures = failures }
