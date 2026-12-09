-- A route previewed on another continent is split by zone on its own
-- continent's map (/efd gpssplit, 2026-12-09): Orgrimmar to Ashenvale on
-- Kalimdor, set out from Booty Bay on the Eastern Kingdoms, read its zones
-- on the Eastern Kingdoms' map, found none at any point, and walked to
-- Ashenvale's middle instead of ending at its border. The route's start
-- kept no map, so the player's own stood in.
local H = require("Harness")

local EK, KALIMDOR, STV, ASHENVALE, ORGRIMMAR = 1415, 1414, 1434, 1440, 1454
local MAPS = {
    [EK] = { mapType = 2 }, [KALIMDOR] = { mapType = 2 },
    [STV] = { mapType = 3, parentMapID = EK, flags = 2, name = "Stranglethorn Vale" },
    [ASHENVALE] = { mapType = 3, parentMapID = KALIMDOR, flags = 2, name = "Ashenvale" },
    [ORGRIMMAR] = { mapType = 3, parentMapID = KALIMDOR, flags = 0, name = "Orgrimmar" },
}

-- GPS.lua's split call, from the continent lookup to its end, with the
-- route engine's split replaced by one that keeps the env it was given.
local function Load()
    local fh = assert(io.open(H.Path("GPS.lua"), "rb"))
    local src = fh:read("*a"):gsub("\r\n", "\n")
    fh:close()
    local s = assert(src:find("local CONTINENT = ", 1, true))
    local def = assert(src:find("local function SplitWalks(steps, dest, origin)", s, true))
    local e = select(2, assert(src:find("\nend\n", def, true)))
    local seen = {}
    local env = setmetatable({
        GPS = {}, Enum = { UIMapType = { Continent = 2, Zone = 3 } },
        bit = { band = function(a, b) return a % (2 * b) >= b and b or 0 end },
        ns = { GPSRoute = { SplitWalks = function(steps, _, _, given) seen.env = given return steps end } },
        DB = function() return {} end,
        PlayerWorldPos = function() return 0, -14450, 498 end,   -- in Booty Bay
        CreateVector2D = function(x, y) return { x = x, y = y } end,
        C_Map = {
            GetMapInfo = function(m) return MAPS[m] end,
            GetBestMapForUnit = function() return STV end,
            GetMapInfoAtPosition = function() return nil end,
            GetMapPosFromWorldPos = function(_, _, m) seen.read = m return nil end,
        },
    }, { __index = _G })
    return assert(load(src:sub(s, e) .. "\nreturn SplitWalks", "=GPS.lua SplitWalks", "t", env))(), seen
end

local ASHENVALE_MIDDLE = { ci = 1, m = ASHENVALE, x = 0.5, y = 0.5, wx = 2752.9, wy = -1185.0 }
local function Steps() return { { kind = "travel", arrive = ASHENVALE_MIDDLE, go = ASHENVALE_MIDDLE } } end
local DEST = { name = "Ashenvale", mapID = ASHENVALE, zone = true }

local tests = {}

function tests.aRouteOnAnotherContinent_readsItsOwnContinent()
    local SplitWalks, seen = Load()
    -- A route kept from before its start kept a map: the player's is not it.
    SplitWalks(Steps(), DEST, { ci = 1, wx = 1806.2, wy = -4381.9 })
    seen.env.zoneAt(1, 2000, -3000)
    H.assertEq(seen.read, KALIMDOR, "Kalimdor's points read on Kalimdor's map")
end

function tests.aStartsMap_isItsCity()
    local SplitWalks, seen = Load()
    SplitWalks(Steps(), DEST, { ci = 1, wx = 1806.2, wy = -4381.9, m = ORGRIMMAR })
    H.assertTrue(seen.env.startCity ~= nil and seen.env.startCity.map == ORGRIMMAR, "set out from Orgrimmar")
    seen.env.zoneAt(1, 2000, -3000)
    H.assertEq(seen.read, KALIMDOR)
end

-- The route's start keeps its map, both where a route is set and replanned.
function tests.theRoutesStart_keepsItsMap()
    local fh = assert(io.open(H.Path("GPS.lua"), "rb"))
    local src = fh:read("*a"):gsub("\r\n", "\n")
    fh:close()
    local n = 0
    for _ in src:gmatch("{ ci = here%.ci, wx = here%.wx, wy = here%.wy, m = here%.m,") do n = n + 1 end
    H.assertTrue(n >= 2, "GPS.Navigated and GPS.Replanned: " .. n)
end

local pass, fail, failures = H.runSuite("GPSSplitContinent", tests)
return { pass = pass, fail = fail, failures = failures }
