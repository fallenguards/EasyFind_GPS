-- A guide's "Take the Zeppelin to Stranglethorn Vale" with its spot at
-- Durotar's tower (2026-12-07: off the wrong zeppelin at Undercity, the GPS
-- took him back to Orgrimmar's tower instead of the zeppelin from Undercity
-- to Grom'gol): the step leads to where that ride lands, any way there.
local H = require("Harness")

local tests = {}

local function Engine()
    local env = H.newEnv()
    local ns = H.newNs(env)
    env.EasyFind._ns = ns
    ns.Caps = { forever = true }
    local function vec(x, y) return { x = x, y = y, GetXY = function(self) return self.x, self.y end } end
    env.CreateVector2D = vec
    -- The guide's tower spot (.goto 1411/1,-4648.55,1321.88) on Durotar's map.
    env.C_Map = {
        GetWorldPosFromMapPos = function(m) if m == 1411 then return 1, vec(1321.88, -4648.55) end end,
        GetMapInfo = function(m) return ({ [1434] = { parentMapID = 1415 }, [1411] = { parentMapID = 1414 } })[m] end,
    }
    H.loadModule("Data_Forever.lua", env, ns)
    H.loadModule("Route.lua", env, ns)
    return ns.GPSRoute, ns.GPSData
end

function tests.theTowersRideToTheZone_landsAtGromgol()
    local Route, data = Engine()
    local spot = { mapID = 1411, x = 0.5, y = 0.13 }
    local land = Route.RideLanding(data, spot, 1434, "Horde")
    H.assertNotNil(land, "the Grom'gol zeppelin boards beside the tower")
    H.assertEq(land.mapID, 1434)
    H.assertTrue(math.abs(land.x - 0.3117) < 0.01 and math.abs(land.y - 0.3045) < 0.01, "Grom'gol's dock")
    H.assertNil(Route.RideLanding(data, spot, 1446, "Horde"), "no ride from there goes to Tanaris")
    H.assertNil(Route.RideLanding(data, spot, 1434, "Alliance"), "the Horde's zeppelin only")
end

local pass, fail, failures = H.runSuite("GPSRideLanding", tests)
return { pass = pass, fail = fail, failures = failures }
