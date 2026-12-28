-- The GPS button on a row: a row that stands for several spots (a kind of
-- node, its bar in the map list) says on hover which spot it leads to and
-- that spot's zone; a row that is one place keeps the plain words.
local H = require("Harness")

local function Load()
    local f = assert(io.open(H.Path("GPS.lua"), "rb"))
    local src = f:read("*a"):gsub("\r\n", "\n")
    f:close()
    local s = assert(src:find("function GPS.RowButtonTip(data)", 1, true))
    local e = assert(src:find("\n-- The GPS button just left of a navigable result row's own icon", s, true))
    local resolved = 0
    local env = setmetatable({
        L = { CTX_GPS = "Navigate (GPS)", GPS_ROW_TO_FMT = "Navigate to %s (%s)" },
        sformat = string.format,
        C_Map = { GetMapInfo = function(id) return id == 1447 and { name = "Azshara" } or nil end },
        GPS = { LeadsTo = function(data) return data.leads or data end },
        ns = { MapSearch = { ResolvePlace = function(data)
            resolved = resolved + 1
            data.destName, data.zoneName = data.spotName, data.spotZone
        end } },
    }, { __index = _G })
    assert(load(src:sub(s, e), "=GPS.lua row button tip", "t", env))()
    return env.GPS.RowButtonTip, function() return resolved end
end

local tests = {}

function tests.aRowOfSeveralSpots_namesTheOneItLeadsTo()
    local Tip, resolved = Load()
    local zoneRow = { name = "Azshara", placeOf = function() end, spotName = "Solid Chest", spotZone = "Azshara" }
    H.assertEq(Tip(zoneRow), "Navigate to Solid Chest (Azshara)", "the kind, not the row's own zone name twice")
    H.assertEq(resolved(), 1, "asked where it is now")
    local bar = setmetatable({ note = "26 zones" }, { __index = { name = "Solid Chest", placeOf = function() end,
        spotName = "Solid Chest", spotZone = "Durotar" } })
    H.assertEq(Tip(bar), "Navigate to Solid Chest (Durotar)", "the kind's bar says which zone it picked")
end

function tests.aProvidersRowInTheBar_isAskedThroughItsPlace()
    local Tip = Load()
    local row = { name = "Copper Vein", leads = { name = "Copper Vein", mapID = 1447, x = 0.5, y = 0.5 } }
    H.assertEq(Tip(row), "Navigate to Copper Vein (Azshara)")
end

function tests.onePlace_orNoSpot_keepsThePlainWords()
    local Tip = Load()
    H.assertEq(Tip({ name = "Innkeeper", mapID = 1447, x = 0.4, y = 0.5 }), "Navigate (GPS)", "the row names it already")
    H.assertEq(Tip({ name = "Solid Chest", placeOf = function() end }), "Navigate (GPS)", "no spot found")
    H.assertEq(Tip(nil), "Navigate (GPS)")
end

local pass, fail, failures = H.runSuite("GPSRowButtonTip", tests)
return { pass = pass, fail = fail, failures = failures }
