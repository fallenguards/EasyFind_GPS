-- The Cenarion Enclave in Darnassus (the druid and hunter trainers)
-- shares its grid tile with Teldrassil's sea floor, more height than the
-- bake's height steps hold at its finest. Baked at that step, the city above
-- came out as one flat floor far under it, joined to nothing, so the place
-- had no walk to it from anywhere. The bake now takes a coarser step on such
-- a tile. Each client's own Kalimdor grid.
local H = require("Harness")
local Inflate = require("Inflate")

local DARNASSUS = { 9532.59, 1880.03, 10238.32, 2938.36 }   -- its map on Kalimdor: south, east, north, west
local CLIENTS = {
    { caps = "forever", files = { "Walk_Kalimdor.lua", "Floors_Forever.lua" } },
    { caps = "era", files = { "Walk_Kalimdor_Era.lua", "Floors_Era.lua" } },
    { caps = "tbc", files = { "Walk_Kalimdor_TBC.lua", "Floors_TBC.lua" } },
    { caps = "mists", files = { "Walk_Kalimdor_Mists.lua" } },
}
-- On Darnassus's map: the bank, and the trainers' spots in the Enclave.
local BANK = { 0.40, 0.42 }
local TRAINERS = { druid = { 0.3477, 0.0737 }, hunter = { 0.4038, 0.0855 } }

local function World(spot)
    local r = DARNASSUS
    return r[3] - spot[2] * (r[3] - r[1]), r[4] - spot[1] * (r[4] - r[2])
end

local function Grid(client)
    local env = H.newEnv()
    local ns = H.newNs(env)
    env.EasyFind._ns = ns
    ns.Caps = { [client.caps] = true }
    env.C_EncodingUtil = { DecodeBase64 = Inflate.DecodeBase64, DecompressString = function(s) return Inflate.Raw(s) end }
    env.GetSubZoneText = function() return "" end
    env.GetZoneText = function() return "" end
    env.GetLocale = function() return "enUS" end
    env.IsIndoors = function() return false end
    for _, f in ipairs(client.files) do H.loadModule(f, env, ns) end
    for _, f in ipairs({ "Floors.lua", "Nav.lua" }) do H.loadModule(f, env, ns) end
    ns.GPS = { PlayerWorldPos = function() return nil end }
    return ns.GPSNav
end

local tests = {}

function tests.theEnclavesTrainers_haveAWalkFromTheBank()
    for _, client in ipairs(CLIENTS) do
        local Nav = Grid(client)
        local bx, by = World(BANK)
        for class, spot in pairs(TRAINERS) do
            local x, y = World(spot)
            local pts = Nav.Path(1, bx, by, x, y)
            H.assertTrue(pts ~= nil and #pts > 1, client.caps .. ", " .. class .. " trainer: a walk from the bank")
        end
    end
end

function tests.theEnclavesGround_standsAtTheCitysHeight()
    for _, client in ipairs(CLIENTS) do
        local Nav = Grid(client)
        local x, y = World(TRAINERS.druid)
        local key, g = Nav.Probe(1, x, y)
        H.assertNotNil(g, client.caps .. ": a floor under the druid trainer's spot (tile " .. tostring(key) .. ")")
        local z = Nav.TrackHeight and Nav.TrackHeight(1, x, y)
        H.assertTrue(z == nil or z > 1290, client.caps .. ": the floor there is the city's, not one far under it: "
            .. tostring(z))
    end
end

local pass, fail, failures = H.runSuite("GPS Cenarion Enclave", tests)
return { pass = pass, fail = fail, failures = failures }
