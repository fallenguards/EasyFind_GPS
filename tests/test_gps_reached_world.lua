-- A city the client maps as a dungeon is a place to go when the travel data
-- reaches its world: Oribos's four maps are dungeon maps, and no row in it
-- had a GPS button (retail, 2026-12-08: "why oribos is still messed up for
-- navigation?"). A dungeon's own map, which nothing reaches, stays refused.
local H = require("Harness")

local function Source()
    local f = assert(io.open(H.Path("GPS.lua"), "rb"))
    local src = f:read("*a"):gsub("\r\n", "\n")
    f:close()
    return src
end

local function Cut(src, from, to)
    local s = assert(src:find(from, 1, true), from)
    local _, e = src:find(to, s, true)
    return src:sub(s, assert(e, to))
end

local function Load(data)
    local GPS = {}
    local env = setmetatable({ GPS = GPS, ns = { GPSData = data } }, { __index = _G })
    assert(load(Cut(Source(), "function GPS.ReachedWorld(ci)", "\nend\n"), "=GPS.lua ReachedWorld", "t", env))()
    return GPS, env
end

local DATA = {
    nodes = { [2] = { n = "Stormwind, Elwynn", ci = 0 } },
    edges = { { kind = "portal", n = "Portal to Oribos", from = { m = 85, ci = 1 }, to = { m = 1673, ci = 2222 } } },
}

local tests = {}

function tests.aWorldACrossingLandsIn_reached()
    local GPS = Load(DATA)
    H.assertTrue(GPS.ReachedWorld(2222), "Oribos, the portal's far end")
    H.assertTrue(GPS.ReachedWorld(1), "Orgrimmar, its near end")
    H.assertTrue(GPS.ReachedWorld(0), "a flight node's world")
    H.assertFalse(GPS.ReachedWorld(36), "a dungeon nothing lands in")
    H.assertFalse(GPS.ReachedWorld(nil))
end

-- Asked before the data is in: nothing is kept, the next ask builds it.
function tests.noDataYet_askedAgainLater()
    local GPS, env = Load(nil)
    H.assertFalse(GPS.ReachedWorld(2222))
    env.ns.GPSData = DATA
    H.assertTrue(GPS.ReachedWorld(2222))
end

function tests.aDungeonMap_refusedOnlyWhereNothingReachesIt()
    local can = Cut(Source(), "function GPS:CanNavigate(data)", "\nend\n")
    H.assertTrue(can:find("if mt == Enum.UIMapType.Dungeon and not data.isDungeonEntrance\n"
        .. "        and not GPS.ReachedWorld((WorldPos(mapID, data.x or 0.5, data.y or 0.5))) then return false end", 1, true)
        ~= nil)
end

local pass, fail, failures = H.runSuite("GpsReachedWorld", tests)
return { pass = pass, fail = fail, failures = failures }
