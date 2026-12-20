-- TBC's Darnassus and the Exodar: no portal joins them (the world database
-- never spawns its object), so the way between them is the boats by
-- Auberdine, from Rut'theran Village's portal.
local H = require("Harness")

local DARNASSUS, EXODAR, RUTTHERAN, AUBERDINE, AZUREMYST = 1457, 1947, 1438, 1439, 1943

local function Load(file, cap)
    local env = H.newEnv()
    local ns = H.newNs(env)
    env.EasyFind._ns = ns
    ns.Caps = { [cap] = true }
    H.loadModule(file, env, ns)
    return assert(ns.GPSData, file .. " sets ns.GPSData")
end

local function Has(data, kind, fromMap, toMap)
    for _, e in ipairs(data.edges) do
        if e.kind == kind and e.from.m == fromMap and e.to.m == toMap then return true end
    end
    return false
end

local tests = {}

function tests.darnassusAndTheExodar_haveNoPortalBetweenThem()
    local data = Load("Data_TBC.lua", "tbc")
    H.assertFalse(Has(data, "portal", DARNASSUS, EXODAR), "Darnassus to the Exodar")
    H.assertFalse(Has(data, "portal", EXODAR, DARNASSUS), "the Exodar to Darnassus")
end

function tests.theWayBetween_isRuttheranAndTheBoats()
    local data = Load("Data_TBC.lua", "tbc")
    H.assertTrue(Has(data, "portal", DARNASSUS, RUTTHERAN), "Darnassus down to Rut'theran Village")
    H.assertTrue(Has(data, "boat", RUTTHERAN, AUBERDINE), "Rut'theran Village to Auberdine")
    H.assertTrue(Has(data, "boat", AZUREMYST, AUBERDINE), "Azuremyst Isle to Auberdine")
end

local pass, fail, failures = H.runSuite("GPS TBC city portals", tests)
return { pass = pass, fail = fail, failures = failures }
