-- Kept to roads, a walk to a baked spot (a dock, a flight master): its
-- costs are searched at the roads' weights, not read from the plain table.
local H = require("Harness")
local Inflate = require("Inflate")

-- Durotar's zeppelin dock to Grom'gol, and the road south of Orgrimmar.
local DOCK = { 1361, -4631 }
local STARTS = { { 1197, -4395 }, { 1250, -4395 }, { 1150, -4410 } }

local env = H.newEnv()
local ns = H.newNs(env)
env.EasyFind._ns = ns
ns.Caps = { forever = true }
env.C_EncodingUtil = { DecodeBase64 = Inflate.DecodeBase64, DecompressString = function(s) return Inflate.Raw(s) end }
for _, f in ipairs({ "Walk_Kalimdor.lua", "Nav.lua" }) do H.loadModule(f, env, ns) end
local Nav = ns.GPSNav

local tests = {}

function tests.theDockIsBaked()
    local spots = ns.GPSNavData[1].spots
    H.assertTrue(spots[math.floor(DOCK[1]) .. ":" .. math.floor(DOCK[2])] ~= nil, "the case this covers")
end

function tests.theWalkNeverSetsOutAwayAndBack()
    Nav.SetRoads(true)
    for _, s in ipairs(STARTS) do
        local pts = Nav.Path(1, s[1], s[2], DOCK[1], DOCK[2])
        H.assertTrue(pts ~= nil, "a walk")
        local south = s[1]
        for i = 1, #pts, 2 do south = math.min(south, pts[i]) end
        H.assertTrue(s[1] - south < 10, s[1] .. ": " .. (s[1] - south) .. " yd south before turning back north")
    end
    Nav.SetRoads(false)
end

-- An end within a few yards of the dock prices as the dock does.
function tests.aBakedCirclePricesAsItsSpot()
    Nav.SetRoads(true)
    local from = { 900, -4400 }
    local spot = Nav.Walk(1, from[1], from[2], DOCK[1], DOCK[2])
    local near = Nav.Walk(1, from[1], from[2], DOCK[1], DOCK[2], { near = 40 })
    Nav.SetRoads(false)
    H.assertTrue(spot ~= nil and near ~= nil, "both walked")
    H.assertTrue(math.abs(spot - near) < 130, "spot " .. spot .. ", circle " .. near)
end

local pass, fail, failures = H.runSuite("GPS roads, baked ends", tests)
return { pass = pass, fail = fail, failures = failures }
