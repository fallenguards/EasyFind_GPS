-- /gps takes TomTom's way of writing a spot ("/way Stranglethorn Vale 34.4
-- 30.3 Weed Whacked", "/way #1434 34.4 30.3"), and /way answers the same
-- while no other addon owns it (2026-12-10).
local H = require("Harness")

local function Load(opts)
    opts = opts or {}
    local f = assert(io.open(H.Path("MapClick.lua"), "rb"))
    local src = f:read("*a"):gsub("\r\n", "\n")
    f:close()
    local s = assert(src:find("function MapClick.Coords(text)", 1, true))
    local e = select(2, assert(src:find("    SlashCmdList.EASYFINDGPSWAY = MapClick.Slash\n    return true\nend\n", s, true)))
    local w = { went = {}, printed = {} }
    local maps = { [1434] = { name = "Stranglethorn Vale", mapType = 3 }, [1453] = { name = "Stormwind City", mapType = 3 } }
    local env = setmetatable({
        MapClick = { PointName = function() return "spot" end },
        C_Map = { GetMapInfo = function(id) return maps[id] end, GetBestMapForUnit = function() return 1453 end },
        Enum = { UIMapType = { Zone = 3 } },
        WorldMapFrame = { IsShown = function() return opts.mapOpen == true end, GetMapID = function() return 1434 end },
        GPS = { NavigateTo = function(_, dest) w.went[#w.went + 1] = dest end },
        EasyFind = { Print = function(_, text) w.printed[#w.printed + 1] = text end },
        L = setmetatable({}, { __index = function(_, k) return k end }),
        SlashCmdList = opts.slash or {},
    }, { __index = _G })
    env._G = env
    for k, v in pairs(opts.globals or {}) do env[k] = v end
    assert(load(src:sub(s, e), "=MapClick.lua slash", "t", env))()
    w.MapClick, w.env = env.MapClick, env
    return w
end

local tests = {}

function tests.theNumbersAlone_asBefore()
    local x, y, name, zone = Load().MapClick.Coords("45.2 60,1")
    H.assertEq(x, 0.452)
    H.assertEq(y, 0.601, "a comma for the point too")
    H.assertNil(name)
    H.assertNil(zone)
end

function tests.tomTomsWay_aZoneBeforeAndANameAfter()
    local x, y, name, zone = Load().MapClick.Coords("Stranglethorn Vale 34.4 30.3 Weed Whacked")
    H.assertEq(zone, "Stranglethorn Vale")
    H.assertEq(x, 0.344)
    H.assertEq(y, 0.303)
    H.assertEq(name, "Weed Whacked")
end

function tests.aZoneByName_orByMapNumber()
    local w = Load()
    w.MapClick.Slash("stranglethorn vale 34.4 30.3 Weed Whacked")
    H.assertEq(w.went[1].mapID, 1434, "the zone's name in any case")
    H.assertEq(w.went[1].name, "Weed Whacked")
    w.MapClick.Slash("#1434 50 50")
    H.assertEq(w.went[2].mapID, 1434, "#1434")
    w.MapClick.Slash("Nowhere Land 50 50")
    H.assertEq(#w.went, 2, "a zone the game does not know goes nowhere")
    H.assertEq(w.printed[1], "GPS_SLASH_USAGE", "and says how to write it")
end

function tests.noZone_theOpenMapElseThePlayersZone()
    local w = Load({ mapOpen = true })
    w.MapClick.Slash("50 50")
    H.assertEq(w.went[1].mapID, 1434, "the map on screen")
    local closed = Load()
    closed.MapClick.Slash("50 50")
    H.assertEq(closed.went[1].mapID, 1453, "the player's zone")
end

function tests.way_onlyWhileNoOtherAddonOwnsIt()
    local free = Load()
    H.assertTrue(free.MapClick.ClaimWay(), "claimed when free")
    H.assertEq(free.env.SLASH_EASYFINDGPSWAY1, "/way")
    local taken = Load({ slash = { TOMTOM_WAY = function() end }, globals = { SLASH_TOMTOM_WAY1 = "/way" } })
    H.assertFalse(taken.MapClick.ClaimWay(), "TomTom keeps it")
    H.assertNil(taken.env.SLASH_EASYFINDGPSWAY1)
end

local pass, fail, failures = H.runSuite("GPSSlashWay", tests)
return { pass = pass, fail = fail, failures = failures }
